--[[
* Addons - Copyright (c) 2023 Ashita Development Team
* Contact: https://www.ashitaxi.com/
* Contact: https://discord.gg/Ashita
*
* This file is part of Ashita.
*
* Ashita is free software: you can redistribute it and/or modify
* it under the terms of the GNU General Public License as published by
* the Free Software Foundation, either version 3 of the License, or
* (at your option) any later version.
*
* Ashita is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
* GNU General Public License for more details.
*
* You should have received a copy of the GNU General Public License
* along with Ashita.  If not, see <https://www.gnu.org/licenses/>.
--]]

addon.name      = 'clamit';
addon.author    = 'DieselPowerXIV';
addon.version   = '2.0-Pre3';
addon.desc      = 'Another (over-engineered) Clamming tracker.';
addon.link      = 'https://github.com/DieselPowerXIV/clamit';

require('common');
local chat = require('chat');
local d3d8 = require('d3d8');
local ffi = require('ffi');
--local fonts = require('fonts');
local imgui = require('imgui');
local data = require('constants');
local d3d8dev = d3d8.get_device();
--[[
Special Constants -- These should never change.
--]]
local BUCKET_KI_ID = 511;				-- Key item id for the clamming bucket... when it works.
local CLAMMING_POINT_TIMER = 16;		-- Default dig timer is 16s. Retail (and at least Phoenix-XI) reduce it to 10s with HQ clamming pants. HorizonXI sets it to 10s by default.
local CLAMMING_POINT_TIMER_HQ = 10;
local CLAMMING_INCIDENT_CHANCE = 37;	-- Default incident chance on the max capacity bucket is reported to be 37% and drop to 32% with the HQ body.
local CLAMMING_INCIDENT_CHANCE_HQ = 32;
local CLAMMING_UPGRADE_WEIGHT = 5;		-- How close to full the bucket has to be for the NPC to offer an upgrade.

local clamit = T {
	-- Settings for Saving
	settings = table_copy(data.default_settings),
	statistics = table_copy(data.default_statistics),
	userdata = table_copy(data.default_userdata),
	-- Message queue. It's a bad idea to print new messages while processing incoming text, so we'll put all messages in here, and go through them in the main loop.
	pending_message_count = 0,	-- Do we have any messages to print out from the text_in processing? Printed out in the main loop.
	pending_messages = T {},	-- Messages to print out from the text_in processing.
	-- Settings for Runtime
	client_language = 'EN', -- Hopefully we can add others later. It will require font work, since the default font won't display japanese characters.
	config_path = AshitaCore:GetInstallPath() .. '\\config\\addons\\' .. addon.name .. '\\';	-- Where to save the settings to.
	addon_path = AshitaCore:GetInstallPath() .. '\\addons\\' .. addon.name .. '\\';				-- Where the addon's files are.
	userstate = T {
		login_started = false,		-- Flagged on first zone packet after logging out.
		logged_in = false,			-- Flagged when the character name is read. (Read with initial load, and when login_started is flagged after a logout and zone in packet). (This is the one we need to check against for the character being active).
		character = nil,			-- Text character name.
		character_cypher = nil,		-- Name_[Hex:ServerID], eg. Joe_FFFF. Used for saving the userdata. (That Hex:ServerID is also how the game names it's per character settings folder).
		loading_done = false,		-- We need this because not everything is loaded as soon as the zone packets come in. (Which is why the settings library doesn't function as well as it should).
		loading_time = 0,			-- Time of last load action - we can track zone loading time with this.
		last_loading_time = 0,		-- Time it took for the last zone load.
		race_id = 1,				-- Auto-updates. Default 1 for Hume Male.
		current_zone = nil,			-- Auto-updates.
		previous_zone = nil,		-- Auto-updates.
		purgonorgo = false,			-- Auto-updates.
		purgonorgo_pending = false,	-- Auto-updates. It takes a little time to update properly when zoning in on the manaclipper, so we use this to keep track, same as with login loading.
		zone_changed = false,		-- Zone change tracking. Flagged if the zone changes, unflagged when the processing is done for it.
		left_purgo = false,			-- If the zone changes, and they've left Bibiki Bay, this one gets flagged.
	},
	-- General Tracking - Things we need to track, but don't need to save.
	tracking = T {
		last_action = 0,			-- Set this to current time whenever an action is performed, used for the window timeouts.
		items_waiting = false,		-- Used to track if the npc has items waiting after a turnin with a full inventory.
		show_override = false,		-- Temporarily override settings and force the bucket window to show. Resets on next load. Also cleared by the hide command.
		gil_per_hour = 0,			-- Calculated gil per hour of the current session.
		reset_my_stats = false,		-- used for reset stats confirmation.
		reset_my_stats_time = 0,	-- used for reset stats confirmation.
	},
	-- Images - populated at load time by load_images().
	--	[id] = T { loaded = false/true, width = 0, height = 0, pointer = nil, },
	item_icons = T {
	},
	gear_icons = T {
		[0] = T { -- Female
			body = T {},
			legs = T {},
		},
		[1]	= T { -- Male
			body = T {},
			legs = T {},
		},
	},
	gil_icon = T {
		loaded = false,
	},
	-- Image sets for the fancy background and frames - populated at load time by load_images().
	window_bg = T {
		[1] = { opacity = 0xCFFFFFFF, stretch_side = false, },
		[2] = { opacity = 0xFFFFFFFF, stretch_side = true, },
		[3] = { opacity = 0xCFFFFFFF, stretch_side = false, },
		[4] = { opacity = 0xFFFFFFFF, stretch_side = true, },
		[5] = { opacity = 0xAFFFFFFF, stretch_side = false, },
		[6] = { opacity = 0xFFFFFFFF, stretch_side = false, },
		[7] = { opacity = 0xFFFFFFFF, stretch_side = false, },
		[8] = { opacity = 0xFFFFFFFF, stretch_side = false, },
	},
	window_bg_load_failed = false, -- Flagged if any of the fancy background images fail to load.
	-- Other
	last_message = "", -- The last message processed by the text_in hook. For debugging.
};

-- Images function
function load_images()
	-- Load the clamming item icons
	for i  = 1, data.items_count do
		local this_item_id = data.items_sort[clamit.settings.general.display_language[1]][i];
		clamit.item_icons[this_item_id] = load_image_file(clamit.addon_path .. 'images\\icons\\' .. this_item_id .. '.png');
	end
	-- Load the gear icons
	clamit.gear_icons[0].body.none = load_image_file(clamit.addon_path .. 'images\\icons\\f_top_gs.png');
	clamit.gear_icons[0].body.hq = load_image_file(clamit.addon_path .. 'images\\icons\\f_top.png');
	clamit.gear_icons[0].body.tp = load_image_file(clamit.addon_path .. 'images\\icons\\f_tp_top.png');
	clamit.gear_icons[0].legs.none = load_image_file(clamit.addon_path .. 'images\\icons\\f_bottom_gs.png');
	clamit.gear_icons[0].legs.hq = load_image_file(clamit.addon_path .. 'images\\icons\\f_bottom.png');
	clamit.gear_icons[1].body.none = load_image_file(clamit.addon_path .. 'images\\icons\\m_top_gs.png');
	clamit.gear_icons[1].body.hq = load_image_file(clamit.addon_path .. 'images\\icons\\m_top.png');
	clamit.gear_icons[1].body.tp = load_image_file(clamit.addon_path .. 'images\\icons\\m_tp_top.png');
	clamit.gear_icons[1].legs.none = load_image_file(clamit.addon_path .. 'images\\icons\\m_bottom_gs.png');
	clamit.gear_icons[1].legs.hq = load_image_file(clamit.addon_path .. 'images\\icons\\m_bottom.png');
	-- Load the Gil icon
	clamit.gil_icon = load_image_file(clamit.addon_path .. 'images\\icons\\gil.png');
	-- Load the fancy bg images
	for i = 1, 8 do
		clamit.window_bg[i].bg = load_image_file(addon.path .. '/images/windows/'..i..'/bg.png');
		if (not clamit.window_bg[i].bg.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].tl = load_image_file(addon.path .. '/images/windows/'..i..'/tl.png');
		if (not clamit.window_bg[i].tl.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].tr = load_image_file(addon.path .. '/images/windows/'..i..'/tr.png');
		if (not clamit.window_bg[i].tr.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].bl = load_image_file(addon.path .. '/images/windows/'..i..'/bl.png');
		if (not clamit.window_bg[i].bl.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].br = load_image_file(addon.path .. '/images/windows/'..i..'/br.png');
		if (not clamit.window_bg[i].br.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].top = load_image_file(addon.path .. '/images/windows/'..i..'/top.png');
		if (not clamit.window_bg[i].top.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].bottom = load_image_file(addon.path .. '/images/windows/'..i..'/bottom.png');
		if (not clamit.window_bg[i].bottom.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].left = load_image_file(addon.path .. '/images/windows/'..i..'/left.png');
		if (not clamit.window_bg[i].left.loaded) then clamit.window_bg_load_failed = true; end
		clamit.window_bg[i].right = load_image_file(addon.path .. '/images/windows/'..i..'/right.png');
		if (not clamit.window_bg[i].right.loaded) then clamit.window_bg_load_failed = true; end
	end
end

function load_image_file(file)
	local this_image = T {
		loaded = false,
		width = 0,
		height = 0,
		texture = nil,
		pointer = nil,
	};
	if (not ashita.fs.exists(file)) then return this_image; end
	local dx_texture_ptr = ffi.new('IDirect3DTexture8*[1]');
	if (ffi.C.D3DXCreateTextureFromFileA(d3d8dev, file, dx_texture_ptr) == ffi.C.S_OK) then
		local texture = d3d8.gc_safe_release(ffi.cast('IDirect3DTexture8*', dx_texture_ptr[0]));
		local result, desc = texture:GetLevelDesc(0);
		if result == 0 then
			this_image.texture = texture;
			this_image.pointer = tonumber(ffi.cast('uint32_t', texture));
			this_image.width   = desc.Width;
			this_image.height  = desc.Height;
			this_image.loaded = true;
		end
	end
	return this_image;
end

function item_image_resource(item_id)
	-- Get the games internal image resource for a specific item id - for if the file failed to load
	-- TODO.
end

function show_body_icon(width, height)
	-- Odd race_id = male, Even = female.
	local this_gender = clamit.userstate.race_id % 2;
	if (check_hq_body()) then
		if (clamit.gear_icons[this_gender].body.hq.loaded) then
			if (not height) then height = clamit.gear_icons[this_gender].body.hq.height; end
			if (not width) then width = clamit.gear_icons[this_gender].body.hq.width; end
			imgui.Image(clamit.gear_icons[this_gender].body.hq.pointer,{width,height});
			if (imgui.IsItemHovered()) then
				if (clamit.settings.general.server_horizonxi and clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_1[1]) then imgui.SetTooltip("You are wearing the HQ clamming top.\nThis reduces the chance of 'incidents'\n on the 4th (200pz) bucket.\n\nThis item is now irrelevant on HorizonXI with Clamming Skill 10+\n ( ^o^)/\\(^_^ )");
				else imgui.SetTooltip("You are wearing the HQ clamming top.\nThis reduces the chance of 'incidents'\n on the 4th bucket."); end
			end
			return true;
		else
			-- Potentially load the in-game resource to use
			return false;
		end
	end
	if (check_tp_body()) then
		if (clamit.gear_icons[this_gender].body.tp.loaded) then
			if (not height) then height = clamit.gear_icons[this_gender].body.tp.height; end
			if (not width) then width = clamit.gear_icons[this_gender].body.tp.width; end
			imgui.Image(clamit.gear_icons[this_gender].body.tp.pointer,{width,height});
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("You are wearing the Teleporting swimming top.\nThis will teleport you to Purgonorgo Island.");
			end
			return true;
		else
			-- Potentially load the in-game resource to use
			return false;
		end
		return
	end
	if (clamit.gear_icons[this_gender].body.none.loaded) then
		if (not height) then height = clamit.gear_icons[this_gender].body.none.height; end
		if (not width) then width = clamit.gear_icons[this_gender].body.none.width; end
		imgui.Image(clamit.gear_icons[this_gender].body.none.pointer,{width,height});
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("You are not wearing the HQ clamming top.");
		end
		return true;
	else
		-- No in-game resource for this one, so nothing to put in this part.
	end
	return false;
end

function show_legs_icon(width, height)
	local this_gender = clamit.userstate.race_id % 2;
	if (check_hq_legs()) then
		if (clamit.gear_icons[this_gender].legs.hq.loaded) then
			if (not height) then height = clamit.gear_icons[this_gender].legs.hq.height; end
			if (not width) then width = clamit.gear_icons[this_gender].legs.hq.width; end
			imgui.Image(clamit.gear_icons[this_gender].legs.hq.pointer,{width,height});
			if (imgui.IsItemHovered()) then
				if (clamit.settings.general.server_horizonxi) then imgui.SetTooltip("You are wearing the HQ clamming pants.\nThis reduces the cooldown for dig actions\non non HorizonXI servers.\nWhat does it do on HorizonXI?\n¯\\_(-_-)_/¯");
				else imgui.SetTooltip("You are wearing the HQ clamming pants.\nThis reduces the cooldown for dig actions."); end
			end
			return true;
		else
			-- Potentially load the in-game resource to use
			return false;
		end
	else
		if (clamit.gear_icons[this_gender].legs.none.loaded) then
			if (not height) then height = clamit.gear_icons[this_gender].legs.none.height; end
			if (not width) then width = clamit.gear_icons[this_gender].legs.none.width; end
			imgui.Image(clamit.gear_icons[this_gender].legs.none.pointer,{width,height});
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("You are not wearing the HQ clamming pants.");
			end
			return true;
		else
			-- Potentially load the in-game resource to use
			return false;
		end
	end
	return false;
end

function show_gil_icon(width, height)
	if (clamit.gil_icon.loaded) then
		if (not height) then height = clamit.gil_icon.height; end
		if (not width) then width = clamit.gil_icon.width; end
		imgui.Image(clamit.gil_icon.pointer,{width,height});
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Money!");
		end
		return true;
	else
		-- Potentially load the in-game resource to use
		return false;
	end
end

function show_item_icon(item_id, width, height)
	if (not item_id) then return false; end
	if (clamit.item_icons[item_id].loaded) then
		if (not height) then height = clamit.item_icons[item_id].height; end
		if (not width) then width = clamit.item_icons[item_id].width; end
		imgui.Image(clamit.item_icons[item_id].pointer,{width,height});
		return true;
	else
		-- Potentially load the in-game resource to use
		return false;
	end
end

function plural_s(input)
	if (type(input) ~= 'number') then return ''; end
	if (input > 1) then return 's';
	else return ''; end
end
function show_item_tooltip(item_id,is_bucket);
	if (not item_id or item_id == nil or type(item_id) ~= 'number') then return; end
	if (not clamit.settings.items_data[item_id] or clamit.settings.items_data[item_id] == nil) then return; end
	local this_tooltip = clamit.settings.items_data[item_id].name[clamit.settings.general.display_language[1]] .. " [" .. clamit.settings.items_data[item_id].weight[1] .. "pz]\n\n";
	if (not clamit.settings.items_data[item_id].disabled[1]) then
		if (clamit.settings.items_data[item_id].skill[1] > 0) then
			if (clamit.settings.items_data[item_id].skill[1] > 100) then this_tooltip = this_tooltip .. "This item has unknown clamming skill requirements!\n\n";
			else this_tooltip = this_tooltip .. "This item requires Lv".. tostring(clamit.settings.items_data[item_id].skill[1]) .." clamming skill.\n\n"; end
		end
		if (clamit.statistics.items_data[item_id].seen > 0) then
			if (is_bucket and (clamit.statistics.items_data[item_id].seen == clamit.userdata.bucket.contents[item_id])) then this_tooltip = this_tooltip .. "First time seen!\n";
			else this_tooltip = this_tooltip .. "Seen " .. format_int(clamit.statistics.items_data[item_id].seen,clamit.settings.general.display_language[1]) .. " time" .. plural_s(clamit.statistics.items_data[item_id].seen) .. ".\n"; end
			this_tooltip = this_tooltip .. string.format("%.2f",tonumber((clamit.statistics.items_data[item_id].seen / clamit.statistics.items_count) * 100)) .. "%% drop rate. (So far).\n";
		else
			this_tooltip = this_tooltip .. "Has not been seen yet!\n";
		end
		if (clamit.statistics.items_data[item_id].breaks > 0) then this_tooltip = this_tooltip .. "\nHas broken " .. format_int(clamit.statistics.items_data[item_id].breaks,clamit.settings.general.display_language[1]) .. " bucket" .. plural_s(clamit.statistics.items_data[item_id].breaks) .. ".\n"; end
		if (clamit.settings.items_data[item_id].use_ah[1] and clamit.settings.items_data[item_id].ah_value[1] > 0) then this_tooltip = this_tooltip .. "\nSell at the Auction House ("..item_value(item_id).."g).";
		elseif (clamit.settings.items_data[item_id].vendor_low[1] == 0 and (not clamit.settings.items_data[item_id].use_ah[1] or (clamit.settings.items_data[item_id].use_ah[1] and clamit.settings.items_data[item_id].ah_value[1] <= 0))) then this_tooltip = this_tooltip .. "\nProbably drop this one.";
		else this_tooltip = this_tooltip .. "\nSell to a Vendor ("..item_value(item_id).."g)."; end
	else
		this_tooltip = this_tooltip .. "This item has been disabled on this server.";
	end
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip(this_tooltip);
	end
end

function get_break_chance_tooltip(break_chance,break_chance_adjusted) -- Specifically for the tooltip on the break chance when there are unseen items.
	local unseen_count = 0;
	local unseen_list = T {};
	local unseen_text = "";
	if (clamit.userdata.bucket.capacity == (clamit.settings.general.server_bucket_capacity[1] * 4) and clamit.userdata.tracking.clamming_skill < clamit.settings.general.bucket_mastery_1[1]) then
		unseen_text = "The 4th bucket is NEVER safe.\n";
	elseif (break_chance == 0) then
			unseen_text = "No known items should break the bucket.\n";
	elseif (break_chance == 100) then
			unseen_text = "Every known item will break the bucket.\n";
	end
	if (break_chance_adjusted) then
		if (unseen_text ~= "") then unseen_text = unseen_text .. "\n"; end
		if (break_chance ~= 100 and break_chance ~= 0) then unseen_text = unseen_text .. "Break chance adjusted due to not having seen all items yet.\n\n"; end
		for i = 1, data.items_count do
			if (not clamit.settings.items_data[data.items_sort[clamit.settings.general.display_language[1]][i]].disabled[1]) then
				if (clamit.statistics.items_data[data.items_sort[clamit.settings.general.display_language[1]][i]].seen == 0) then
					unseen_count = unseen_count + 1;
					unseen_list[unseen_count] = data.items_sort[clamit.settings.general.display_language[1]][i];
				end
			end
		end
		if (unseen_count <= 5) then
			unseen_text = unseen_text .. "You have not yet seen:\n";
			for i = 1, unseen_count do
				unseen_text = unseen_text .. clamit.settings.items_data[unseen_list[i]].name[clamit.settings.general.display_language[1]] .. "\n";
			end
		else
			unseen_text = tostring(unseen_count) .. " items haven't been seen yet!\n";
		end
	else
	end
	return unseen_text;
end

-- General Functions
function add_message(message,is_verbose) -- Message queueing, so we aren't blocking up the text_in processing.
	if (is_verbose and not clamit.settings.general.verbose[1]) then return end
	if (message ~= nil) then
		clamit.pending_message_count = clamit.pending_message_count + 1;
		if (is_verbose) then clamit.pending_messages[clamit.pending_message_count] = chat.message("(verbose) ") .. message;
		else clamit.pending_messages[clamit.pending_message_count] = message; end
	end
end

function print_messages()
	if (clamit.pending_message_count > 0) then
		for i = 1, clamit.pending_message_count do
			print(chat.header(addon.name) .. clamit.pending_messages[i]);
		end
		clamit.pending_message_count = 0;
		clamit.pending_messages = T {};
	end
end

function format_int(number, lang)
	if (string.len(number) < 4) then return number end
	lang = tostring(lang) or "EN";
	-- Language specific number formatting, defaults to English style. Still only uses the groupings of 3 type formats.
	local this_thou = ",";
	local this_dec = ".";
	if (lang:any("ES","DE")) then
		this_thou = ".";
		this_dec = ",";
	end
	if (lang == "FR") then
		this_thou = " ";
		this_dec = ",";
	end
	if (number ~= nil and number ~= '' and type(number) == 'number') then
		local _, _, minus, int, fraction =
			tostring(number):find('([-]?)(%d+)[.]?(%d*)'); -- computer doesn't care about language, decimal is always '.'
		-- we sometimes get a nil int from the above tostring, just return number in those cases
		if (int == nil) then return number end
		-- reverse the int-string and append a separator to all blocks of 3 digits
		int = int:reverse():gsub("(%d%d%d)", "%1"..this_thou);
		-- add the decimal if there is a fraction.
		if (tonumber(fraction) ~= nil) then fraction = this_dec .. fraction; end
		-- reverse the int-string back remove an optional comma and put the
		-- optional minus and fractional part back
		return minus .. int:reverse():gsub("^,", "") .. fraction;
	else
		return 'NaN';
	end
end

function check_hq_legs()
	local hq_legs = false;
    local inventory = AshitaCore:GetMemoryManager():GetInventory();
	if (inventory ~= nil) then
		local leg_equipped = inventory:GetEquippedItem(7);
		if (leg_equipped ~= nil) then
			local leg_item = inventory:GetContainerItem((bit.band(leg_equipped.Index, 0xFF00) / 256), bit.band(leg_equipped.Index, 0x00FF));
			if (data.clamming_hq_legs:contains(leg_item.Id)) then hq_legs = true; end
		end
	end
	return hq_legs;
end

function check_hq_body()
	local hq_body = false;
    local inventory = AshitaCore:GetMemoryManager():GetInventory();
	if (inventory ~= nil) then
		local body_equipped = inventory:GetEquippedItem(5);
		if (body_equipped ~= nil) then
			local body_item = inventory:GetContainerItem((bit.band(body_equipped.Index, 0xFF00) / 256), bit.band(body_equipped.Index, 0x00FF));
			if (data.clamming_hq_body:contains(body_item.Id)) then hq_body = true; end
		end
	end
	return hq_body;
end

function check_tp_body()
	local tp_body = false;
    local inventory = AshitaCore:GetMemoryManager():GetInventory();
	if (inventory ~= nil) then
		local body_equipped = inventory:GetEquippedItem(5);
		if (body_equipped ~= nil) then
			local body_item = inventory:GetContainerItem((bit.band(body_equipped.Index, 0xFF00) / 256), bit.band(body_equipped.Index, 0x00FF));
			if (data.clamming_tp_body:contains(body_item.Id)) then tp_body = true; end
		end
	end
	return tp_body;
end

function check_bucket_ki() -- Last I check this didn't actually work on HorizonXI's version of Ashita, so it's not being used for now.
	return AshitaCore:GetMemoryManager():GetPlayer():HasKeyItem(511);
end

function check_purgo()
	local this_zone = AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0) or nil;
	if (this_zone ~= 4) then return false; end
	local this_player = GetPlayerEntity();
	if (this_player ~= nil) then
		local this_pos_x = this_player.Movement.LocalPosition.X;
		local this_pos_y = this_player.Movement.LocalPosition.Y;
		if (this_pos_x < data.purgonorgo_boundaries.max_x and this_pos_x > data.purgonorgo_boundaries.min_x and this_pos_y < data.purgonorgo_boundaries.max_y and this_pos_y > data.purgonorgo_boundaries.min_y) then return true;
		else return false; end
	else
		return false; -- Can't verify it, so assume we aren't in Purgonorgo Island
	end
end

function check_horizon()
	local this_first_item = AshitaCore:GetResourceManager():GetItemById(17478); -- MNK AF weapon. Customised on Horizon.
	if (not this_first_item or this_first_item == nil) then return false; end
	local this_second_item = AshitaCore:GetResourceManager():GetItemById(10234); -- Unused on retail, custom quest item on Horizon.
	if (not this_first_item or this_first_item == nil) then return false; end
	return ((this_first_item.Name[1] == "Tekko Kagi") and (this_second_item.Name[1] == "Frank's Stick"));
	-- Could also use items 10222-10229, as they are the new ToAU quest items, or 17188 as that's the modified RNG AF weapon.
end

function session_timer(timer,is_elapsed)
	local elapsed = 0;
	if (not is_elapsed) then
		if (not clamit.userdata.session.start_time or clamit.userdata.session.start_time == 0) then return '0'; end
		elapsed = math.floor((ashita.time.clock()['ms'] - clamit.userdata.session.start_time) / 1000);
	else
		if (not timer or timer == 0) then return '0'; end
		elapsed = math.floor(timer / 1000);
	end
    local days = math.floor(elapsed / 86400)
    local hours = math.floor((elapsed % 86400) / 3600)	-- 86400+
    local minutes = math.floor((elapsed % 3600) / 60)	-- 3600+
    local secs = math.floor(elapsed % 60)				-- 60+
	local output = '';
	if (elapsed >= 86400) then
		output = tostring(days) .. ':';
	end
	if (elapsed >= 3600) then
		if (elapsed >= 86400) then output = output .. pad_to(tostring(hours),2,true,'0') .. ':';
		else output = tostring(hours) .. ':'; end
	end
	if (elapsed >= 60) then
		if (elapsed >= 3600) then output = output .. pad_to(tostring(minutes),2,true,'0') .. ':';
		else output = tostring(minutes) .. ':'; end
		output = output .. pad_to(tostring(secs),2,true,'0');
	else
		output = tostring(secs);
	end
	return output;
end

--[[ Duplicated from the settings lib, because it's still useful but not available through including the lib.
* Serializes a key to a clean value that is save-safe.
*
* @param {any} k - The key to check.
* @return {string} The prepared key for serialization.
--]]
local function serialize_key(k)
	return switch(type(k), {
		['boolean'] = function ()
			return tostring(k);
		end,
		['number'] = function ()
			-- Handle infinite number conditions..
			local snum = { [tostring(1/0)] = '1/0', [tostring(-1/0)] = '-1/0', [tostring(0/0)] = '0/0', };
			return snum[tostring(k)] or ("%.17g"):format(k);
		end,
		['string'] = function ()
			return ('%q'):fmt(k):gsub('\010', 'n'):gsub('\026', '\\026');
		end,
		[switch.default] = function ()
			error('Invalid key type being serialized.');
		end,
	});
end

--[[ Duplicated from the settings lib, because it's still useful but not available through including the lib.
* Returns true if the given key is considered valid based on its type.
*
* @param {any} k - The key to check.
* @return {boolean} True if valid, false otherwise.
--]]
function is_valid_key(k)
	return switch(type(k), {
		['boolean'] = function () return true; end,
		['number'] = function () return true; end,
		['string'] = function () return true; end,
		[switch.default] = function () return false; end,
	});
end

--[[ Duplicated from the settings lib, because it's still useful but not available through including the lib.
* Processes a settings table, converting it to a string to be written to disk. (Recursive!)
*
* @param {table} s - The settings table to process.
* @param {string} p - The parent level string to prepend to any configurations to be saved.
* @return {table, string} A table containing all found parent strings to be used to initialize sub-tables. The configuration data converted to a string.
--]]
function process_settings (s, p)
	local parents = T{ };
	local ret = '';

	-- Process the table converting values to a valid string representation..
	for k, v in pairs(s) do
		-- Recursively handle tables..
		if (type(v) == 'table') then
			-- Prepare the key..
			local key = '[' + serialize_key(k) + ']';

			-- Store the table path as a parent..
			local parent = (p or ''):append(key);
			parents:insert(#parents + 1, parent);

			-- Process the table..
			local ip, is = process_settings(v, parent);
			if (#ip > 0) then
				ip:each(function (pv)
					parents:insert(#parents + 1, pv);
				end);
			end

			-- Append the processed values..
			ret = ret:append(is);
		else
			if (is_valid_key(k)) then
				-- Prepare the key..
				local key = '[' + serialize_key(k) + ']';

				-- Process valid non-table values..
				switch(type(v), {
					['boolean'] = function ()
						ret = ret:append(('%s = %s;\n'):fmt((p or ''):append(key), tostring(v)));
					end,
					['number'] = function ()
						-- Handle infinite number conditions..
						local snum = { [tostring(1/0)] = '1/0', [tostring(-1/0)] = '-1/0', [tostring(0/0)] = '0/0', };
						ret = ret:append(('%s = %s;\n'):fmt((p or ''):append(key), snum[tostring(v)] or ("%.17g"):format(v)));
					end,
					['string'] = function ()
						ret = ret:append(('%s = %s;\n'):fmt((p or ''):append(key), ('%q'):fmt(v):gsub('\010', 'n'):gsub('\026', '\\026')));
					end,

					-- Consider all other Lua types as non-valid settings data..
					[switch.default] = function ()
						error(('[%s] Unsupported settings type detected while parsing settings file: %s -- %s'):fmt(addon.name, (p or ''):append(key), type(v)));
					end
				});
			end
		end
	end
	return parents, ret;
end

-- Custom settings functions.
function write_data_file(file, data) -- Moslty copied from settings lib, very slightly modified for what we need here.
	local p, s = process_settings(data,'settings');
	local f = io.open(file, 'w+');
	if (f == nil) then return false; end
	f:write('require(\'common\');\n\n');
	f:write('local settings = T{ };\n');
	p:each(function (v) f:write(('%s = T{ };\n'):fmt(v)); end);
	f:write(s);
	f:write('\nreturn settings;\n');
	f:close();
	return true;
end

function save_settings()
	local file = clamit.config_path .. 'settings.lua';
	if (not ashita.fs.exists(clamit.config_path)) then ashita.fs.create_dir(clamit.config_path); end
	write_data_file(file, clamit.settings);
end

function save_statistics()
	local file = clamit.config_path .. 'statistics.lua';
	if (not ashita.fs.exists(clamit.config_path)) then ashita.fs.create_dir(clamit.config_path); end
	write_data_file(file, clamit.statistics);
end

function save_userdata()
	-- Double check there's actually a character for the settings to be saved for...
	if (clamit.userstate.character_cypher == nil or clamit.userstate.character_cypher == "" or clamit.userstate.character_cypher == "_0" or not clamit.userstate.logged_in) then return; end
	if (not ashita.fs.exists(clamit.config_path .. clamit.userstate.character_cypher .. '\\')) then ashita.fs.create_dir(clamit.config_path .. clamit.userstate.character_cypher .. '\\'); end
	write_data_file(clamit.config_path .. clamit.userstate.character_cypher .. '\\userdata.lua', clamit.userdata);
end

function load_settings()
	local file = clamit.config_path .. 'settings.lua';
	local new_file = false;
	if (not ashita.fs.exists(file)) then
		-- Settings file doesn't exist, must be a new install, so save instead to initialise the file, since it's new also make the HorizonXI changes if we need to
		clamit.settings = table_copy(data.default_settings);
		if (check_horizon()) then
			table_merge(clamit.settings.items_data,data.server_items_data.horizon);
			clamit.settings.general.server_horizonxi = true;
			clamit.settings.general.server_disables_items[1] = true;
		end
		save_settings();
	end
	if (true) then
		local settings = nil;
		local status, err = pcall(function () settings = loadfile(file)(); end);
		if (status == false or type(settings) ~= 'table') then
			add_message(chat.warning('Failed to load a settings file: ') .. chat.message(file));
			if (status == false) then add_message(chat.error('Error: ' .. err));
			elseif (type(settings) ~= 'table') then add_message(chat.error('Error: ') .. chat.error('Settings file did not return a table.')); end
			add_mesage(chat.warning('Settings have been reverted to default values.'));
			-- Reset to default settings and save since the file was bad.
			clamit.settings = table_copy(data.default_settings);
			if (check_horizon()) then
				table_merge(clamit.settings.items_data,data.server_items_data.horizon);
				clamit.settings.general.server_horizonxi = true;
				clamit.settings.general.server_disables_items[1] = true;
			end
			save_settings();
			return
		end
		clamit.settings = table_copy(data.default_settings);
		table_merge(clamit.settings,settings);
	end
end

function load_statistics()
	local file = clamit.config_path .. 'statistics.lua';
	local new_file = false;
	if (not ashita.fs.exists(file)) then
		-- Statistics file doesn't exist, must be a new install, so save instead to initialise the file, since it's new also make the HorizonXI changes if we need to
		clamit.statistics = table_copy(data.default_statistics);
		save_statistics();
	end
	if (true) then
		local statistics = nil;
		local status, err = pcall(function () statistics = loadfile(file)(); end);
		if (status == false or type(statistics) ~= 'table') then
			add_message(chat.warning('Failed to load a statistics file: ') .. chat.message(file));
			if (status == false) then add_message(chat.error('Error: ' .. err));
			elseif (type(statistics) ~= 'table') then add_message(chat.error('Error: ') .. chat.error('Statistics file did not return a table.')); end
			add_message(chat.warning('Statistics have been reverted to default values.'));
			-- Reset to default statistics and save since the file was bad.
			clamit.statistics = table_copy(data.default_settings);
			save_statistics();
			return
		end
		clamit.statistics = table_copy(data.default_statistics);
		table_merge(clamit.statistics,statistics);
	end
end

function load_userdata()
	-- Double check there's actually a character for the settings to be saved for...
	if (clamit.userstate.character_cypher == nil or clamit.userstate.character_cypher == "" or clamit.userstate.character_cypher == "_0" or not clamit.userstate.logged_in) then return; end
	local file = clamit.config_path .. clamit.userstate.character_cypher .. '\\userdata.lua';
	if (not ashita.fs.exists(file)) then
		-- Settings file doesn't exist, most likely the first load on this character, so we'll reset the data to defaults and save the file.
		clamit.userdata = table_copy(data.default_userdata);
		save_userdata();
	else
		local userdata = nil;
		local status, err = pcall(function () userdata = loadfile(file)(); end);
		if (status == false or type(userdata) ~= 'table') then
			add_message(chat.warning('Failed to load a settings file: ') .. chat.message(file));
			if (status == false) then add_message(chat.error('Error: ' .. err));
			elseif (type(userdata) ~= 'table') then add_message(chat.error('Error: ') .. chat.error('Settings file did not return a table.')); end
			add_message(chat.warning('Settings have been reverted to default values.'));
			-- Reset userdata to default and save since the file was bad.
			clamit.userdata = table_copy(data.default_userdata);
			save_userdata();
			return
		end
		clamit.userdata = table_copy(data.default_userdata);
		table_merge(clamit.userdata,userdata);
	end
end

function reset_defaults()
	clamit.settings = table_copy(data.default_settings);
	if (check_horizon()) then
		table_merge(clamit.settings.items_data,data.server_items_data.horizon);
		clamit.settings.general.server_horizonxi = true;
		clamit.settings.general.server_disables_items[1] = true;
	end
	save_settings();
end

-- Login/out functions for keeping track of current character, and saving/loading their data.
function process_logout()
	-- End the session if we need to
	if (clamit.settings.general.end_session_leave[1] and clamit.userdata.session.start_time > 0) then clear_session(); end
	-- Logging out or zoning loses anything in the bucket or waiting to be collected from the NPC
	zone_bucket(true);
	-- Save settings and userdata.
	save_userdata();
	save_settings();
	-- Clear the userstate - no convenient table to copy for this one.
	clamit.userstate.login_started = false;
	clamit.userstate.logged_in = false;
	clamit.userstate.character = nil;
	clamit.userstate.character_cypher = nil;
	clamit.userstate.loading_done = false;
	clamit.userstate.loading_time = 0;
	clamit.userstate.last_loading_time = 0;
	clamit.userstate.race_id = 1;
	clamit.userstate.current_zone = nil;
	clamit.userstate.previous_zone = nil;
	clamit.userstate.purgonorgo = false;
	clamit.userstate.purgonorgo_pending = false;
	clamit.userstate.zone_changed = false;
	clamit.userstate.left_purgo = false;
	-- Reset userdata to defaults between characters - we can leave the main settings without any problems, since it's not user-specific, and we already saved.
	clamit.userdata = table_copy(data.default_userdata);
end

function process_login()
	local this_name = AshitaCore:GetMemoryManager():GetParty():GetMemberName(0) or nil;
	-- If we don't get an actual name from this, then no character is not actually logged in, so we can use that as the true login check.
	if (this_name ~= nil and this_name ~= "") then
		local this_server_id = AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0) or nil;
		clamit.userstate.login_started = true;
		clamit.userstate.logged_in = true;
		clamit.userstate.character = this_name;
		clamit.userstate.character_cypher = this_name .. '_' .. string.format("%X",this_server_id);
		-- Load userdata
		load_userdata();
		if (check_horizon()) then
			clamit.settings.general.server_horizonxi = true;
			clamit.settings.general.server_disables_items[1] = true;
		end
	end
end

function process_zone() -- For use in the main loop, to check for zone changes, and finish login/zone in processes.
	if (not clamit.userstate.loading_done and clamit.userstate.login_started) then
	-- loading in hasn't completed yet (loading_done=false), but there is a character (login_started=true means the login process has at least started)
	-- since logging in and zoning in are treated the same by the game we need to process both possibilities here.
		local this_player = GetPlayerEntity(); -- We need the player entity to be able to check for being at Purgonorgo Island, and it's also useable as a loading check.
		if (this_player ~= nil) then
			-- If the login process hasn't completed, try and complete it now. (Every login counts as a zone load, but not every zone load is a login).
			if (not clamit.userstate.logged_in) then
				process_login();
				if (clamit.userstate.logged_in) then
					if (clamit.userdata.bucket.active) then
						-- Logged in with an active bucket, assume a crash, which means items are lost...
						add_message("Logged in with an active bucket. Items have been lost from the bucket.");
						zone_bucket(true);
					end
				end
			end
			-- Since we have the player entity, we'll update the userstate with the race_id
			clamit.userstate.race_id = this_player.Race;
			-- Now we check the zone
			local this_zone = AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0) or nil;
			if (this_zone ~= clamit.userstate.current_zone) then
				-- The zone has changed (counts on first login too), but we also need to know if we have just left Bibiki Bay and Purgonorgo Island (Boarding the manaclipper counts).
				if (clamit.userstate.current_zone == 4 and clamit.userstate.purgonorgo) then clamit.userstate.left_purgo = true; end
				-- Update the previous_zone in our tracking variables.
				clamit.userstate.previous_zone = clamit.userstate.current_zone;
				clamit.userstate.zone_changed = true;
			end
			-- Set the current_zone 
			clamit.userstate.current_zone = this_zone;
			-- If we're in Bibiki Bay we also want to check if we're at Purgonorgo Island.
			if (this_zone == 4) then
				local this_pos_x = this_player.Movement.LocalPosition.X;
				local this_pos_y = this_player.Movement.LocalPosition.Y;
				if (this_pos_x == 0 and this_pos_y == 0) then
					-- If the pos's are 0, we're still loading in.
					clamit.userstate.purgonorgo_pending = true;
				else
					-- If you're in a specific set of coordinates in Bibiki Bay, then you are at Purgonorgo Island.
					if (this_pos_x < data.purgonorgo_boundaries.max_x and this_pos_x > data.purgonorgo_boundaries.min_x and this_pos_y < data.purgonorgo_boundaries.max_y and this_pos_y > data.purgonorgo_boundaries.min_y) then
						clamit.userstate.purgonorgo = true;
						-- Also start the session if it's set to start on arrival (unless there's already one active).
						if (clamit.settings.general.start_session_arrive[1] and clamit.userdata.session.start_time == 0) then clamit.userdata.session.start_time = ashita.time.clock()['ms']; end
					else
						clamit.userstate.purgonorgo = false;
					end
				end
			else
				-- We're not in Bibiki Bay, so we're also not at Purgonorgo Island.
				clamit.userstate.purgonorgo = false;
			end
			if (clamit.userstate.loading_time > 0) then
				clamit.userstate.last_loading_time = (ashita.time.clock()['ms'] - clamit.userstate.loading_time) / 1000;
			end
			clamit.userstate.loading_done = true;
			clamit.userstate.loading_time = 0;
		end
	else
	-- We're not processing a login anymore, but we might need to check if we've finished zoning in to Purgonorgo Isle
		if (clamit.userstate.purgonorgo_pending) then
			local this_player = GetPlayerEntity();
			if (this_player ~=nil) then
				local this_pos_x = this_player.Movement.LocalPosition.X;
				local this_pos_y = this_player.Movement.LocalPosition.Y;
				if (this_pos_x ~= 0 or this_pos_y ~= 0) then
					clamit.userstate.purgonorgo = check_purgo();
					clamit.userstate.purgonorgo_pending = false;
				end
			end
		end
	end
end

function zone_bucket(is_logout) -- Call this when logging out or changing zone from purgonorgo
	is_logout = is_logout or false;
	if (clamit.userstate.left_purgo or is_logout) then
		if (clamit.userdata.bucket.active) then
			if (clamit.userdata.bucket.items_count > 0 or clamit.tracking.items_waiting) then
				add_message("You left Purgonorgo Island, logged out or had a game crash. All items in your bucket or still waiting to be claimed have been lost!",true);
				-- Convert bucket items into lost items statistics. Can't do anything about items waiting at the NPC unfortunately.
				process_break(true);
			end
			-- We don't want to fully reset the bucket, because zoning only drops the items from it, so clear the items, leave it active, and leave the weight and capacity as is.
			clamit.userdata.bucket.zoned = true;
			clamit.userdata.bucket.items_count = 0;
			clamit.userdata.bucket.items_count_unique = 0;
			clamit.userdata.bucket.contents = T {};
			clamit.userstate.left_purgo = false;
			-- If you zone with items waiting at the NPC due to full inventory, they also get flushed.
			clamit.tracking.items_waiting = false;
			-- If the session is set to clear on logout/zone, clear it.
			if (clamit.settings.general.end_session_leave[1]) then clear_session(); end
		end
	end
end

-- Functions for prcessing the clamming activities.
function clear_bucket()
	-- Clear the current bucket
	clamit.userdata.bucket = table_copy(data.default_userdata.bucket);
end

function clear_session()
	-- set the previous session info to the current.
	if (clamit.userdata.session.start_time ~= 0) then
		clamit.userdata.tracking.last_session_time = ashita.time.clock()['ms'] - clamit.userdata.session.start_time;
		clamit.userdata.tracking.last_session_value = contents_value(clamit.userdata.session.gained);
		clamit.userdata.tracking.last_session_buckets = clamit.userdata.session.buckets_count;
	end
	-- Clear the current session
	clamit.userdata.session = table_copy(data.default_userdata.session);
end

function reset_statistics()
	-- Reset the main part of the data
	clamit.statistics = table_copy(data.default_statistics);
	-- Clear session info
	clamit.userdata.session = table_copy(data.default_userdata.session);
	clamit.userdata.tracking.last_session_time = 0;
	clamit.userdata.tracking.last_session_value = 0;
	clamit.userdata.tracking.last_session_buckets = 0;
	-- If there's an active bucket, count those into the fresh stats, and start a new session
	if (clamit.userdata.bucket.active) then
		-- Start the new session
		clamit.userdata.session.start_time = ashita.time.clock()['ms'];
		clamit.userdata.session.buckets_count = 1;
		clamit.statistics.buckets_count = 1;
		local this_first_bucket = get_bucket_capacity(1);
		if (clamit.userdata.bucket.capacity > this_first_bucket) then
			-- The bucket has been upgraded at least once, update that info
			local this_current_bucket = check_which_bucket();
			if (this_current_bucket > 1) then
				clamit.userdata.session.buckets_upgrades = clamit.userdata.session.buckets_upgrades + (this_current_bucket - 1);
				clamit.statistics.buckets_upgrades = clamit.statistics.buckets_upgrades + (this_current_bucket - 1);
			end
		end
		if (clamit.userdata.bucket.items_count > 0) then
			-- There's items recorded in there, so update that info too
			for i = 1, data.items_count do
				local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
				if (clamit.userdata.bucket.contents[this_item] ~= nil) then
					clamit.statistics.items_count_unique = clamit.statistics.items_count_unique + 1;
					-- Item specific statistics
					clamit.statistics.items_data[this_item].seen = clamit.userdata.bucket.contents[this_item];
					clamit.statistics.items_data[this_item].seen_bucket = clamit.userdata.bucket.contents[this_item];
					-- Session
					clamit.userdata.session.items_count = clamit.userdata.session.items_count + clamit.userdata.bucket.contents[this_item];
					clamit.userdata.session.items_count_unique = clamit.userdata.session.items_count_unique + 1;
					clamit.userdata.session.seen[this_item] = clamit.userdata.bucket.contents[this_item];
				end
			end
			clamit.statistics.items_count_bucket_unique = clamit.userdata.bucket.items_count_unique;
			clamit.statistics.items_count_bucket = clamit.userdata.bucket.items_count;
		end
		add_message("Your statistics data has been reset. Currently active bucket taken into account.");
	else
		add_message("Your statistics data has been reset.");
	end
	save_statistics();
	save_userdata();
end

function process_item(item_id) -- Does not check for matching items, only processes with the actual item_id. We'll still double check it's a valid bit of data though.
	item_id = tonumber(item_id);
	if (not item_id or item_id == nil) then return false; end
	-- Add it to the bucket
	clamit.userdata.bucket.items_count = clamit.userdata.bucket.items_count + 1;
	if (not clamit.userdata.bucket.contents[item_id] or clamit.userdata.bucket.contents[item_id] == nil) then
		clamit.userdata.bucket.contents[item_id] = 1;
		clamit.userdata.bucket.items_count_unique = clamit.userdata.bucket.items_count_unique + 1;
	else
		clamit.userdata.bucket.contents[item_id] = clamit.userdata.bucket.contents[item_id] + 1;
	end
	clamit.userdata.bucket.weight = clamit.userdata.bucket.weight + clamit.settings.items_data[item_id].weight[1];
	-- Add it to the session
	clamit.userdata.session.items_count = clamit.userdata.session.items_count + 1;
	if (clamit.userdata.session.seen[item_id] ~= nil) then
		clamit.userdata.session.seen[item_id] = clamit.userdata.session.seen[item_id] + 1;
	else
		clamit.userdata.session.seen[item_id] = 1;
		clamit.userdata.session.items_count_unique = clamit.userdata.session.items_count_unique + 1;
	end
	-- Add it to the statistics
	clamit.statistics.items_count = clamit.statistics.items_count + 1;
	if (clamit.userdata.bucket.items_count > clamit.statistics.items_count_bucket) then
		clamit.statistics.items_count_bucket = clamit.userdata.bucket.items_count;
		add_message("New record for highest total number of items in a single bucket! (" .. clamit.userdata.bucket.items_count .. ")",true);
	end
	if (clamit.userdata.bucket.items_count_unique > clamit.statistics.items_count_bucket_unique) then
		clamit.statistics.items_count_bucket_unique = clamit.userdata.bucket.items_count_unique;
		add_message("New record for highest total number of unique items in a single bucket! (" .. clamit.userdata.bucket.items_count_unique .. ")",true);
	end
	if (clamit.statistics.items_data[item_id].seen == 0) then
		clamit.statistics.items_count_unique = clamit.statistics.items_count_unique + 1;
		if (clamit.settings.general.new_item_msg[1]) then add_message("New Item: "..chat.success(clamit.settings.items_data[item_id].name[clamit.settings.general.display_language[1]]).."!"); end
	end
	clamit.statistics.items_data[item_id].seen = clamit.statistics.items_data[item_id].seen + 1;
	if (clamit.userdata.bucket.contents[item_id] > clamit.statistics.items_data[item_id].seen_bucket) then
		clamit.statistics.items_data[item_id].seen_bucket = clamit.userdata.bucket.contents[item_id];
		add_message("New record for total number of " .. chat.success(clamit.settings.items_data[item_id].name[clamit.settings.general.display_language[1]]) .. " in a single bucket! (" .. clamit.statistics.items_data[item_id].seen_bucket .. ")",true);
	end
end

function un_process_item(item_id) -- For the remove item command.
	item_id = tonumber(item_id);
	if (not item_id or item_id == nil) then return false; end
	if (clamit.userdata.bucket.contents[item_id] == nil) then return false; end
	-- Remove it from the bucket
	if (clamit.userdata.bucket.contents[item_id] ~= 0) then
		clamit.userdata.bucket.items_count = clamit.userdata.bucket.items_count - 1;
		if (clamit.userdata.bucket.items_count < 0) then clamit.userdata.bucket.items_count = 0; end
		clamit.userdata.bucket.contents[item_id] = clamit.userdata.bucket.contents[item_id] - 1;
		if (clamit.userdata.bucket.contents[item_id] <= 0) then
			clamit.userdata.bucket.contents[item_id] = nil;
			clamit.userdata.bucket.items_count_unique = clamit.userdata.bucket.items_count_unique - 1;
			if (clamit.userdata.bucket.items_count_unique < 0) then clamit.userdata.bucket.items_count_unique = 0; end
		end
		clamit.userdata.bucket.weight = clamit.userdata.bucket.weight - clamit.settings.items_data[item_id].weight[1];
		if (clamit.userdata.bucket.weight < 0) then clamit.userdata.bucket.weight = 0; end
	else
		clamit.userdata.bucket.contents[item_id] = nil;
	end
	-- Remove it from the session
	if (clamit.userdata.session.seen[item_id] ~= nil and clamit.userdata.session.seen[item_id] ~= 0) then
		clamit.userdata.session.items_count = clamit.userdata.session.items_count - 1;
		if (clamit.userdata.session.items_count < 0) then clamit.userdata.session.items_count = 0; end
		clamit.userdata.session.seen[item_id] = clamit.userdata.session.seen[item_id] - 1;
		if (clamit.userdata.session.seen[item_id] <= 0) then
			clamit.userdata.session.seen[item_id] = nil;
			clamit.userdata.session.items_count_unique = clamit.userdata.session.items_count_unique - 1;
			if (clamit.userdata.session.items_count_unique < 0) then clamit.userdata.session.items_count_unique = 0; end
		end
	else
		clamit.userdata.session.seen[item_id] = nil;
	end
	-- Remove it from the statistics
	clamit.statistics.items_count = clamit.statistics.items_count - 1;
	if (clamit.statistics.items_count < 0) then clamit.statistics.items_count = 0; end
	if (clamit.statistics.items_data[item_id].seen > 0) then
		clamit.statistics.items_data[item_id].seen = clamit.statistics.items_data[item_id].seen - 1;
		if (clamit.statistics.items_data[item_id].seen < 0) then
			clamit.statistics.items_data[item_id].seen = 0;
			clamit.statistics.items_count_unique = clamit.statistics.items_count_unique - 1;
			if (clamit.statistics.items_count_unique < 0) then clamit.statistics.items_count_unique = 0; end
		end
	end
	-- Even if this previous amount of this item was the record count, we can't be sure it was the first instance, so no adjusting the record count...
	return true;
end

function process_turnin()
	if (not clamit.userdata.bucket.broken) then
		-- If there's items in there, do the statistics.
		if (clamit.userdata.bucket.items_count > 0) then
			local this_total_value = 0;
			for k, v in pairs(clamit.userdata.bucket.contents) do
				-- Statistics
				if (clamit.statistics.items_data[k].gained == 0) then clamit.statistics.items_gained_count_unique = clamit.statistics.items_gained_count_unique + 1; end
				clamit.statistics.items_data[k].gained = clamit.statistics.items_data[k].gained + v;
				if (v > clamit.statistics.items_data[k].gained_bucket) then clamit.statistics.items_data[k].gained_bucket = v; end
				local this_item_value = item_value(k);
				this_total_value = this_total_value + (this_item_value * v);
				-- Session
				if (clamit.userdata.session.gained[k] ~= nil) then
					clamit.userdata.session.gained[k] = clamit.userdata.session.gained[k] + v;
				else
					clamit.userdata.session.gained[k] = v;
					clamit.userdata.session.items_gained_unique = clamit.userdata.session.items_gained_unique + 1;
				end
			end
			-- Statistics
			if (clamit.userdata.bucket.items_count > clamit.statistics.items_gained_count_bucket) then
				clamit.statistics.items_gained_count_bucket = clamit.userdata.bucket.items_count;
				add_message("New highest number of items gained in a single bucket: " .. chat.color(chat.colors.Violet,format_int(clamit.userdata.bucket.items_count)) .. "g!",true);
			end
			if (clamit.userdata.bucket.items_count_unique > clamit.statistics.items_gained_count_bucket_unique) then
				clamit.statistics.items_gained_count_bucket_unique = clamit.userdata.bucket.items_count_unique;
				add_message("New highest number of unique items gained in a single bucket: " .. chat.color(chat.colors.Violet,format_int(clamit.userdata.bucket.items_count_unique)) .. "g!",true);
			end
			clamit.statistics.value_gained = clamit.statistics.value_gained + this_total_value;
			if (this_total_value > clamit.statistics.value_gained_bucket) then
				clamit.statistics.value_gained_bucket = clamit.statistics.value_gained_bucket + this_total_value;
				add_message("New highest value gained in a single bucket: " .. chat.color(chat.colors.Violet,format_int(this_total_value)) .. "g!",true);
			end
			clamit.statistics.items_gained_count = clamit.statistics.items_gained_count + clamit.userdata.bucket.items_count;
			-- Session
			clamit.userdata.session.items_gained = clamit.userdata.session.items_gained + clamit.userdata.bucket.items_count;
		end
		-- Session
		clamit.userdata.session.buckets_turnins = clamit.userdata.session.buckets_turnins + 1;
		clamit.statistics.buckets_turnins = clamit.statistics.buckets_turnins + 1;
		-- Per bucket empty turnin statistics
		if (clamit.userdata.tracking.last_upgrade_weight == clamit.userdata.bucket.weight) then
			clamit.statistics.buckets_empty = clamit.statistics.buckets_empty + 1;
		end
	end
	clear_bucket();
end

function process_break(from_zone)
	if (clamit.userdata.bucket.items_count > 0) then
		local this_total_value = 0;
		for k, v in pairs(clamit.userdata.bucket.contents) do
			-- Statistics
			if (clamit.statistics.items_data[k].lost == 0) then clamit.statistics.items_lost_count_unique = clamit.statistics.items_lost_count_unique + 1; end
			clamit.statistics.items_data[k].lost = clamit.statistics.items_data[k].lost + v;
			if (v > clamit.statistics.items_data[k].lost_bucket) then clamit.statistics.items_data[k].lost_bucket = v; end
			local this_item_value = item_value(k);
			this_total_value = this_total_value + (this_item_value * v);
			-- Session
			if (clamit.userdata.session.lost[k] ~= nil) then
				clamit.userdata.session.lost[k] = clamit.userdata.session.lost[k] + v;
			else
				clamit.userdata.session.lost[k] = v;
				clamit.userdata.session.items_lost_unique = clamit.userdata.session.items_lost_unique + 1;
			end
		end
		-- Statistics
		if (clamit.userdata.bucket.items_count > clamit.statistics.items_lost_count_bucket) then
			clamit.statistics.items_lost_count_bucket = clamit.userdata.bucket.items_count;
			add_message("New highest number of items lost in a single bucket: " .. chat.color(chat.colors.Tomato,format_int(clamit.userdata.bucket.items_count)) .. "g!",true);
		end
		if (clamit.userdata.bucket.items_count_unique > clamit.statistics.items_lost_count_bucket_unique) then
			clamit.statistics.items_lost_count_bucket_unique = clamit.userdata.bucket.items_count_unique;
			add_message("New highest number of unique items lost in a single bucket: " .. chat.color(chat.colors.Tomato,format_int(clamit.userdata.bucket.items_count)) .. "g!",true);
		end
		clamit.statistics.value_lost = clamit.statistics.value_lost + this_total_value;
		if (this_total_value > clamit.statistics.value_lost_bucket) then
			clamit.statistics.value_lost_bucket = clamit.statistics.value_lost_bucket + this_total_value;
			add_message("New highest value lost in a single bucket: " .. chat.color(chat.colors.Tomato,format_int(this_total_value)) .. "g!",true);
		end
		clamit.statistics.items_lost_count = clamit.statistics.items_lost_count + clamit.userdata.bucket.items_count;
		-- Session
		clamit.userdata.session.items_lost = clamit.userdata.session.items_lost + clamit.userdata.bucket.items_count;
	end
	-- Bucket clearing & status updates (weight are left as is, because they still count even without the items).
	if (from_zone) then
		clamit.userdata.bucket.zoned = true;
	else
		clamit.userdata.bucket.broken = true;
	end
	clamit.userdata.bucket.items_count = 0;
	clamit.userdata.bucket.items_count_unique = 0;
	clamit.userdata.bucket.contents = T {};
	-- Break statistics if it's an actual break.
	if (not from_zone) then
		-- Session
		clamit.userdata.session.buckets_breaks = clamit.userdata.session.buckets_breaks + 1;
		-- Statistics
		clamit.statistics.buckets_broken = clamit.statistics.buckets_broken + 1;
	end
end

function process_dig_timer()
	if (clamit.settings.dig_timer.start_time == 0) then return; end
	local seconds_since_dig = math.floor((ashita.time.clock()['ms'] - clamit.settings.dig_timer.start_time)/1000);
	if (seconds_since_dig >= clamit.settings.dig_timer.duration) then
		-- The timer has finished. Clear the counter.
		clamit.settings.dig_timer.start_time = 0;
		if (not clamit.settings.dig_timer.count_up[1]) then clamit.settings.dig_timer.counter = 0;
		else clamit.settings.dig_timer.counter = clamit.settings.dig_timer.duration; end
		-- Play the dig ready sounder.
		play_dig_ready();
	else
		-- The timer is still going, update the counter, which is what will be displayed as the timer progress.
		if (not clamit.settings.dig_timer.count_up[1]) then clamit.settings.dig_timer.counter = clamit.settings.dig_timer.duration - seconds_since_dig;
		else clamit.settings.dig_timer.counter = seconds_since_dig; end
	end
end

function process_gph()
	
	if (clamit.userdata.session.start_time ~= 0 and clamit.userdata.session.start_time ~= nil) then
		local session_seconds = math.floor((ashita.time.clock()['ms'] - clamit.userdata.session.start_time) / 1000);
		local current_value = contents_value(clamit.userdata.session.gained);
		if (clamit.settings.display.bucket.subtract_bucket_price[1]) then current_value = current_value - (clamit.userdata.session.buckets_count * clamit.settings.general.server_bucket_price[1]); end
		-- If it's been less than an hour, and the value is 0 or less, we'll just use the current value.
		if (session_seconds < 3600 and current_value < 1) then clamit.tracking.gil_per_hour = current_value;
		-- If it's been more than an hour, or the value is greater than 0, we'll do the proper calculations.
		else clamit.tracking.gil_per_hour = math.floor(current_value / (session_seconds / 3600)); end
	else
		clamit.tracking.gil_per_hour = 0;
	end
end

function get_item_matches(search)
	-- For partial string matching to items for use with the '/clammit add x' and '/clamit remove x' command options. It's a bit of a kludge, but it's good enough for government work.
	if (search == nil or search == "") then return 0, T { }, 0; end
	search = string.lower(search);
	local find_count = 0; -- This one to tell us how many unique items matched,
	local search_result = T { }; -- This one for keeping track of which ones were found already,
	local exact_match = 0;
	for k, v in pairs(data.items_lookup) do
		if (string.match(k, search)) then
			if (not search_result:contains(v)) then
				find_count = find_count + 1;
				table.insert(search_result, v);
			end
			if (k == search) then
				exact_match = v;
			end
		end
	end
	return find_count, search_result, exact_match;
end

function add_remove_item(is_adding, item_string)
	-- Manually add or remove an item from the active bucket.
	local this_add_remove = "add";
	if (not is_adding) then this_add_remove = "remove"; end
	local this_matches, this_result, this_exact = get_item_matches(item_string);
	if (this_matches == 0 or this_matches == nil or this_result[1] == nil or not this_result[1]) then
		-- No matches
		add_message("No matches found. Cannot " .. this_add_remove .. " item.");
	elseif (this_matches > 1 and this_exact == 0) then
		-- Multiple matches
		add_message("Multiple matches found. Cannot " .. this_add_remove .. " item. Some items may be easier to use their Item ID.");
		for _, v in pairs(this_result) do
			add_message("  Potential match: " .. chat.color1(2,data.items_data[v].name[clamit.settings.general.display_language[1]]) .. " [Item ID: " .. tostring(v) .. "]");
		end
	elseif (this_matches == 1 or this_exact ~= 0) then
		-- Single match, check if the bucket is active...
		local this_item = 0;
		if (this_exact ~= 0) then this_item = this_exact;
		else this_item = this_result[1]; end
		if (clamit.userdata.bucket.active) then
			-- Bucket active, go ahead and add or remove.
			if (is_adding) then
				process_item(this_item);
				add_message("Added 1 " .. chat.success(data.items_data[this_item].name[clamit.settings.general.display_language[1]]) .. " to the active bucket.");
			else
				if (un_process_item(this_result[1])) then
					add_message("Removed 1 " .. chat.success(data.items_data[this_item].name[clamit.settings.general.display_language[1]]) .. " from the active bucket.");
				else
					add_message("Could not remove " .. chat.success(data.items_data[this_item].name[clamit.settings.general.display_language[1]]) .. " from the active bucket.");
				end
			end
		else
			-- No bucket.
			add_message("No active bucket. Cannot " .. this_add_remove .. " item: " .. chat.success(data.items_data[this_item].name[clamit.settings.general.display_language[1]]) .. ".");
			return;
		end
	end
end

-- Sound playing functions.
function play_sounder(sounder_settings,sounder_files, random_override)
	-- Cancel if the variables are duds
	if (not sounder_settings or not sounder_files or sounder_settings == nil or sounder_files == nil) then return false; end
	-- Work out the randomizer if needed
	local this_sound_index = 0;
	if (sounder_settings.randomize[1] or random_override) then this_sound_index = math.random(sounder_files.sound_list_count);
	else this_sound_index = sounder_settings.sound_selected[1]; end
	-- Make the filename - since Ashita does have any kind of volume options, we have to cheat and make separate files with different volume...
	local this_sound_file = addon.path .. 'sounders/' .. sounder_files.sound_list[this_sound_index].filename .. '_' .. data.sounders_volume[sounder_settings.sound_volume] .. '.wav';
	-- Make sure the file exists.
	if (not ashita.fs.exists(this_sound_file)) then add_message("Sound file not found: "..this_sound_file,true); return; end
	-- Play it!
	ashita.misc.play_sound(this_sound_file);
	add_message("Playing Sounder: " .. chat.success(chat.symbols.unicode.MusicEighthNote) .. sounder_files.sound_list[this_sound_index].label .. chat.success(chat.symbols.unicode.MusicEighthNote),true);
end
-- Play specific sounders
function play_dig_ready(override)
	if (clamit.settings.sounders.dig_ready.enabled[1] or override) then play_sounder(clamit.settings.sounders.dig_ready,data.sounders.dig_ready); end;
end
function play_bucket_break(override)
	if (clamit.settings.sounders.bucket_break.enabled[1] or override) then play_sounder(clamit.settings.sounders.bucket_break,data.sounders.bucket_break); end
end
function play_bucket_full(override)
	if (clamit.settings.sounders.bucket_full.enabled[1] or override) then play_sounder(clamit.settings.sounders.bucket_full,data.sounders.bucket_full); end
end
function play_haha(override)
	-- This one takes settings from bucket_break, since it plays on a very specific break, but those settings aren't automatically saved so we need to update them (it's a kludge).
	clamit.settings.sounders.haha.enabled[1] = clamit.settings.sounders.bucket_break.enabled[1];
	clamit.settings.sounders.haha.sound_volume = clamit.settings.sounders.bucket_break.sound_volume;
	if ((clamit.settings.sounders.haha.enabled[1] and clamit.settings.general.easter_eggs[1]) or override) then play_sounder(clamit.settings.sounders.haha,data.sounders.haha,true); end;
end
function play_wow(override)
	-- This one takes settings from bucket_full, since it plays on a very specific full, but those settings aren't automatically saved so we need to update them (it's a kludge).
	clamit.settings.sounders.wow.enabled[1] = clamit.settings.sounders.bucket_full.enabled[1];
	clamit.settings.sounders.wow.sound_volume = clamit.settings.sounders.bucket_full.sound_volume;
	if ((clamit.settings.sounders.wow.enabled[1] and clamit.settings.general.easter_eggs[1]) or override) then play_sounder(clamit.settings.sounders.wow,data.sounders.wow,true); end
end

function break_chance()
	-- Some basic checks first
	if (clamit.userdata.bucket.broken or not clamit.userdata.bucket.active) then return 0, false; end
	local this_available_weight = clamit.userdata.bucket.capacity - clamit.userdata.bucket.weight;
	if (this_available_weight <= 0) then return 100, false; end
	local this_heaviest = 0;
	local this_lightest = clamit.settings.general.server_bucket_capacity[1] * 4;
	local this_heaviest = 20;
	local this_lightest = 3;
	local this_bucket_4 = get_bucket_capacity(4)
	local this_incident_chance = CLAMMING_INCIDENT_CHANCE;
	if (check_hq_body()) then -- If the HQ body is equipped, the incident chances are lower.
		this_incident_chance = CLAMMING_INCIDENT_CHANCE_HQ;
	end
	-- Find the lightest and heaviest items
	for i = 1, data.items_count do
		local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
		if (not clamit.settings.items_data[this_item].disabled[1] and not (clamit.settings.general.server_horizonxi and (clamit.settings.items_data[this_item].skill[1] > 0 and clamit.settings.items_data[this_item].skill[1] <= 100))) then
			if (clamit.settings.items_data[this_item].weight[1] > this_heaviest) then this_heaviest = clamit.settings.items_data[this_item].weight[1]; end
			if (clamit.settings.items_data[this_item].weight[1] < this_lightest) then this_lightest = clamit.settings.items_data[this_item].weight[1]; end
		end
	end
	if (this_lightest > this_available_weight) then return 100, false; end -- Everything can break the bucket.
	if (this_heaviest <= this_available_weight and clamit.userdata.bucket.capacity ~= this_bucket_4) then return 0, false; end -- Nothing can break the bucket
	if (this_heaviest <= this_available_weight and clamit.userdata.bucket.capacity == this_bucket_4) then return this_incident_chance, false; end -- Only an incident can break the bucket
	-- Basics checks are done, now we actually have to calculate the break chance.
	local this_unseen_items = 0;
	local this_break_adjusted = false;
	local this_total_items = 0;
	local this_total_breaking_items = 0;
	local this_break_chance = 0;
	for i = 1, data.items_count do
		local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
		if (not clamit.settings.items_data[this_item].disabled[1] and not (clamit.settings.general.server_horizonxi and (clamit.settings.items_data[this_item].skill[1] > 0 and clamit.settings.items_data[this_item].skill[1] <= 100))) then
			-- Item isn't disabled, add it to the calculations.
			this_total_items = this_total_items + clamit.statistics.items_data[this_item].seen;
			if (clamit.settings.items_data[this_item].weight[1] > this_available_weight) then
				-- This item can break the bucket.
				if (clamit.statistics.items_data[this_item].seen > 0) then
					-- We've seen it before, so add to the counter
					this_total_breaking_items = this_total_breaking_items + clamit.statistics.items_data[this_item].seen;
				else
					-- We haven't seen it before, so we need to pad the counters to make it less wrong.
					this_total_items = this_total_items + 1;
					this_total_breaking_items = this_total_breaking_items + 1;
					this_unseen_items = this_unseen_items + 1;
				end
			else
				-- This item cannot break the bucket.
				if (clamit.statistics.items_data[this_item].seen <= 0) then
					-- We haven't seen it before, so we need to pad the counters to make it less wrong, even though it can't break the bucket.
					this_total_items = this_total_items + 1;
					this_unseen_items = this_unseen_items + 1;
				end
			end
		end
	end
	-- If there are unseen items, set the 'adjusted' flag, but only if anything can actually break the bucket.
	if (this_unseen_items > 0 and this_total_breaking_items > 0) then this_break_adjusted = true; end
	-- Get the actual chance, but only if anything can break the bucket.
	if (this_total_breaking_items > 0) then
		if (this_total_breaking_items >= this_total_items) then
			-- Everything can break it.
			this_break_chance = 100;
		else
			this_break_chance = (this_total_breaking_items / this_total_items) * 100;
		end
	end
	-- Adjust for 4th bucket incidents.
	if (clamit.userdata.bucket.capacity == this_bucket_4) then
		-- Because incidents supercede item breaks, we have to adjust the previously calculated amount to fit into (100-incident), then add the incident chance to make up the 100.
		this_break_chance = (this_break_chance * ((100 - this_incident_chance) / 100)) + this_incident_chance;
	end -- We won't return anything about having done this calculation since the render portion can easily check if it's the 4th bucket, unlike the unseen item adjustement.
	return this_break_chance, this_break_adjusted;
end

function item_value(item_id)
	if (not item_id or not clamit.settings.items_data[item_id]) then return 0; end
	if (clamit.settings.items_data[item_id].use_ah[1] and clamit.settings.items_data[item_id].ah_value[1] > 0) then return clamit.settings.items_data[item_id].ah_value[1];
	elseif (not clamit.settings.display.bucket.world_vendor_values[1]) then return clamit.settings.items_data[item_id].vendor_high[1];
	else return clamit.settings.items_data[item_id].vendor_low[1]; end
end
function weight_color(weight_diff)
	if (type(weight_diff) ~= 'number' or not clamit.settings.thresholds.w_enabled[1]) then return clamit.settings.display.colorset.default; end
	if (weight_diff >= 0 and weight_diff <= clamit.settings.thresholds.w_full[1]) then return clamit.settings.display.colorset.w_full;
	elseif ((weight_diff > clamit.settings.thresholds.w_full[1] and weight_diff < clamit.settings.thresholds.w_high[1]) or weight_diff < 0) then return clamit.settings.display.colorset.w_high;
	elseif (weight_diff >= clamit.settings.thresholds.w_high[1] and weight_diff < clamit.settings.thresholds.w_mid[1]) then return clamit.settings.display.colorset.w_mid;
	elseif (weight_diff >= clamit.settings.thresholds.w_mid[1] and weight_diff < clamit.settings.thresholds.w_low[1]) then return clamit.settings.display.colorset.w_low;
	elseif (weight_diff >= clamit.settings.thresholds.w_low[1] and weight_diff < clamit.settings.thresholds.w_vlow[1]) then return clamit.settings.display.colorset.w_vlow;
	elseif (weight_diff >= clamit.settings.thresholds.w_vlow[1] and clamit.settings.general.server_horizonxi) then return clamit.settings.display.colorset.w_vlow;
	elseif (weight_diff >= clamit.settings.thresholds.w_vlow[1] and not clamit.settings.general.server_horizonxi) then return clamit.settings.display.colorset.default;
	else return clamit.settings.display.colorset.default; end
end
function item_value_color(value)
	if (type(value) ~= 'number' or not clamit.settings.thresholds.v_i_enabled[1]) then return clamit.settings.display.colorset.default; end
	if (value >= clamit.settings.thresholds.v_i_high[1]) then return clamit.settings.display.colorset.v_high;
	elseif (value < clamit.settings.thresholds.v_i_high[1] and value >= clamit.settings.thresholds.v_i_mid[1]) then return clamit.settings.display.colorset.v_mid;
	elseif (value < clamit.settings.thresholds.v_i_mid[1] and value >= clamit.settings.thresholds.v_i_low[1]) then return clamit.settings.display.colorset.v_low;
	elseif (value < clamit.settings.thresholds.v_i_low[1] and value >= clamit.settings.thresholds.v_i_vlow[1]) then return clamit.settings.display.colorset.default;
	elseif (value < clamit.settings.thresholds.v_i_vlow[1] and value >= clamit.settings.thresholds.v_i_neg[1]) then return clamit.settings.display.colorset.v_vlow;
	elseif (value < clamit.settings.thresholds.v_i_neg[1]) then return clamit.settings.display.colorset.v_neg;
	else return clamit.settings.display.colorset.default; end
end
function bucket_value_color(value)
	if (type(value) ~= 'number' or not clamit.settings.thresholds.v_b_enabled[1]) then return clamit.settings.display.colorset.default; end
	if (value >= clamit.settings.thresholds.v_b_high[1]) then return clamit.settings.display.colorset.v_high;
	elseif (value < clamit.settings.thresholds.v_b_high[1] and value >= clamit.settings.thresholds.v_b_mid[1]) then return clamit.settings.display.colorset.v_mid;
	elseif (value < clamit.settings.thresholds.v_b_mid[1] and value >= clamit.settings.thresholds.v_b_low[1]) then return clamit.settings.display.colorset.v_low;
	elseif (value < clamit.settings.thresholds.v_b_low[1] and value >= clamit.settings.thresholds.v_b_vlow[1]) then return clamit.settings.display.colorset.default;
	elseif (value < clamit.settings.thresholds.v_b_vlow[1] and value >= clamit.settings.thresholds.v_b_neg[1]) then return clamit.settings.display.colorset.v_vlow;
	elseif (value < clamit.settings.thresholds.v_b_neg[1]) then return clamit.settings.display.colorset.v_neg;
	else return clamit.settings.display.colorset.default; end
end
function session_value_color(value)
	if (type(value) ~= 'number' or not clamit.settings.thresholds.v_s_enabled[1]) then return clamit.settings.display.colorset.default; end
	if (value >= clamit.settings.thresholds.v_s_high[1]) then return clamit.settings.display.colorset.v_high;
	elseif (value < clamit.settings.thresholds.v_s_high[1] and value >= clamit.settings.thresholds.v_s_mid[1]) then return clamit.settings.display.colorset.v_mid;
	elseif (value < clamit.settings.thresholds.v_s_mid[1] and value >= clamit.settings.thresholds.v_s_low[1]) then return clamit.settings.display.colorset.v_low;
	elseif (value < clamit.settings.thresholds.v_s_low[1] and value >= clamit.settings.thresholds.v_s_vlow[1]) then return clamit.settings.display.colorset.default;
	elseif (value < clamit.settings.thresholds.v_s_vlow[1] and value >= clamit.settings.thresholds.v_s_neg[1]) then return clamit.settings.display.colorset.v_vlow;
	elseif (value < clamit.settings.thresholds.v_s_neg[1]) then return clamit.settings.display.colorset.v_neg;
	else return clamit.settings.display.colorset.default; end
end
function chance_color(chance)
	if (type(chance) ~= 'number') then return clamit.settings.display.colorset.default; end
end

function contents_value(contents)
	-- Calculate the value of a set of contents - bucket contents, session gains, etc...
	local totals = 0;
	if (contents ~= nil and contents ~= {}) then
		for k, v in pairs(contents) do
			if (v > 0 and v ~= nil and k ~= nil and k ~= '') then
				if (clamit.settings.items_data[k].use_ah[1] and clamit.settings.items_data[k].ah_value[1] > 0) then
					totals = totals + (clamit.settings.items_data[k].ah_value[1] * v);
				elseif (clamit.settings.display.bucket.world_vendor_values[1]) then
					totals = totals + (clamit.settings.items_data[k].vendor_low[1] * v);
				else
					totals = totals + (clamit.settings.items_data[k].vendor_high[1] * v);
				end
			end
		end
	end
	return totals;
end
function contents_weight(contents)
	-- Calculate the value of a set of contents - bucket contents, session gains, etc...
	local totals = 0;
	if (contents ~= nil and contents ~= {}) then
		for k, v in pairs(contents) do
			if (v > 0 and v ~= nil and k ~= nil and k ~= '') then
				totals = totals + (clamit.settings.items_data[k].weight[1] * v);
			end
		end
	end
	return totals;
end

function check_which_bucket()
	local this_bucket_1 = clamit.settings.general.server_bucket_capacity[1];
	if (clamit.userdata.tracking.clamming_skill > 0 and clamit.settings.general.server_horizonxi) then
		local this_bm = 0;
		if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_1[1]) then this_bm = 1; end
		if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_2[1]) then this_bm = 2; end
		if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_3[1]) then this_bm = 3; end
		this_bucket_1 = (clamit.settings.general.server_bucket_capacity[1] * (1 + this_bm));
	end
	local this_bucket_2 = this_bucket_1 + clamit.settings.general.server_bucket_capacity[1];
	local this_bucket_3 = this_bucket_2 + clamit.settings.general.server_bucket_capacity[1];
	local this_bucket_4 = this_bucket_3 + clamit.settings.general.server_bucket_capacity[1];
	if (clamit.userdata.bucket.capacity == this_bucket_1) then return 1;
	elseif (clamit.userdata.bucket.capacity == this_bucket_2) then return 2;
	elseif (clamit.userdata.bucket.capacity == this_bucket_3) then return 3;
	elseif (clamit.userdata.bucket.capacity == this_bucket_4) then return 4;
	else return 1; end
end

function get_bucket_capacity(bucket_number)
	if (type(bucket_number) ~= 'number') then bucket_number = 1; end
	local this_bm = 0;
	if (clamit.userdata.tracking.clamming_skill > 0 and clamit.settings.general.server_horizonxi) then
		if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_1[1]) then this_bm = 1; end
		if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_2[1]) then this_bm = 2; end
		if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_3[1]) then this_bm = 3; end
	end
	local this_capacity = clamit.settings.general.server_bucket_capacity[1] * (1 + this_bm);;
	if (bucket_number > 1) then this_capacity = this_capacity + ((bucket_number - 1) * clamit.settings.general.server_bucket_capacity[1]); end
	return this_capacity;
end

function pad_to(str, num, start, fill)
	-- Useful for making the display look tidier.
	num = tonumber(num) or 0;
	if (string.len(str) < num) then
		local count = num - string.len(str);
		fill = fill or " ";
		if (start) then
			for _ = 1, count do
				str = fill .. str;
			end
		else
			for _ = 1, count do
				str = str .. fill;
			end
		end
	end
	return str;
end


--[[%%PACKET_IN%%--]]
ashita.events.register('packet_in', 'packet_in_callback1', function (e)
	-- The basics of this comes from the settings lib, but that lib doesn't account for the loading delay, and so fails for what we need.
	if (e.id == 0x000A) then -- Zone In (Also fires on login).
		if (not clamit.userstate.login_started) then
			-- This is mostly used as a way to know when we're coming back in from switching characters, since we set it false on logout. Necessary stuff for actually keeping character data from blending together and causing problems...
			clamit.userstate.login_started = true;
		end
		-- Because it's not instant, set this to false - process_zone() will set it to true when it gets the data we need. Means we don't need to do all that stuff every single run of the main loop.
		clamit.userstate.loading_done = false;
		clamit.userstate.loading_time = ashita.time.clock()['ms'];
		process_zone();
	end
	if (e.id == 0x000B) then -- Zone Out (Also logout). We only care about the logout here, since we're running process_zone() in the main loop to catch the things that take a moment longer to load.
		local readSuccess, logoutFlag = pcall(string.byte, e.data_modified, 0x04 + 1)
		if readSuccess and logoutFlag == 1 then
			process_logout();
		end
	end
end);

--[[%%LOAD%%--]]
ashita.events.register('load', 'load_callback1', function ()
	load_settings();
	load_statistics();
	process_login();
	process_zone();
	load_images();
	clamit.tracking.last_action = ashita.time.clock()['ms'];
end);

--[[%%UNLOAD%%--]]
ashita.events.register('unload', 'unload_callback1', function ()
	save_settings();
	save_userdata();
end);

function show_command_list(is_error)
	if (is_error) then -- If is_error is true, it means they tried a command we haven't setup, so print a message about that...
        add_message(chat.error('Unknown command!'));
    end
    add_message(chat.message('Available commands:'));
	add_message(chat.message("/clamit [config]"));
	add_message( "  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Toggle the config window."));
	add_message(chat.message("/clamit help"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Show this list."));
	add_message(chat.message("/clamit show"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Show the bucket window (unless it's disabled out of area)."));
	add_message(chat.message("/clamit show override"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Temporarily override the out of area setting."));
	add_message(chat.message("/clamit hide"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "End the timer for the bucket display."));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "(Also ends the show override)."));
	add_message(chat.message("/clamit clear"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Clear the current session."));
	add_message(chat.message("/clamit clear bucket"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Clear the contents of the bucket."));
	add_message(chat.message("/clamit clear both"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Clear the current session and the contents of the bucket."));
	if (clamit.settings.general.advanced[1]) then
	add_message(chat.message("/clamit add \"Item Name\""));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "** Add an item to the active bucket."));
	add_message(chat.message("/clamit remove \"Item Name\""));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "** Remove an item from the active bucket."));
	add_message(chat.message("/clamit search \"Item Name\""));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "** Search the potential drops list (Defaults to all)."));
	end
	add_message(chat.message("/clamit save"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Save the current settings / data."));
	add_message(chat.message("/clamit load"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Load the settings / data, losing any changes not saved."));
	add_message(chat.message("/clamit defaults"));
	add_message("  " .. chat.symbols.unicode.MiddleDot .. chat.color1(6, "Reset the settings back to default. Does not clear statistics data."));
end

--[[%%COMMAND%%--]]
ashita.events.register('command', 'command_callback1', function (e)
	local args = e.command:args();
	if (#args == 0 or not args[1]:any('/clamit')) then return; end -- The purpose of the :any() is actually to allow variations eg: :any('/clamit','/clam','/ci','/whatever') would mean this would process all of those commands.
	-- Block all related commands. (Stops something else using the same /command).
	e.blocked = true;


	-- /clamit or /clamit config
	if (#args == 1 or (#args >= 2 and args[2]:any('config'))) then
		clamit.settings.display.config_visible[1] = not clamit.settings.display.config_visible[1];
		return;
	end

	
	-- /clamit skill [x]
	if (#args >= 2 and args[2]:any('skill')) then
		if (#args == 2) then
			add_message("Specify skill level to set, Eg. /clamit skill 10");
			add_message("Exact level is not too important, just the multiples of 10 to account for bucket capacity.");
		elseif (#args > 2) then
			local this_number = tonumber(args[3]);
			if (this_number) then
				clamit.userdata.tracking.clamming_skill = this_number;
				if (this_number >= clamit.settings.general.bucket_mastery_1[1]) then
					clamit.userdata.tracking.bucket_mastery = 1;
				end
				if (this_number >= clamit.settings.general.bucket_mastery_2[1]) then
					clamit.userdata.tracking.bucket_mastery = 2;
				end
				if (this_number >= clamit.settings.general.bucket_mastery_3[1]) then
					clamit.userdata.tracking.bucket_mastery = 3;
				end
			else
				add_message("You must specify a valid number.");
			end
		end
		return;
	end

	-- /clamit help
	if (#args >= 2 and args[2]:any('help')) then
		show_command_list(false); -- false because it's not an error;
		return;
	end

	-- /clamit verbose
	if (#args >= 2 and args[2]:any('verbose')) then
		if (#args == 2) then
			clamit.settings.general.verbose[1] = not clamit.settings.general.verbose[1];
		elseif (#args == 3) then
			if (args[3] == 'on') then clamit.settings.general.verbose[1] = true;
			elseif (args[3] == 'off') then clamit.settings.general.verbose[1] = false;
			else clamit.settings.general.verbose[1] = not clamit.settings.general.verbose[1]; end
		end
		save_settings();
		return;
	end

	-- /clamit show [override]
	if (#args >= 2 and args[2]:any('show')) then
		if (#args == 2) then
			clamit.tracking.last_action = ashita.time.clock()['ms'];
			return;
		elseif (#args >= 3 and args[3]:any('override')) then
			clamit.tracking.show_override = true;
			return;
		end
	end

	-- /clamit hide
	if (#args >= 2 and args[2]:any('show')) then
		clamit.tracking.last_action = 0;
		clamit.tracking.show_override = false;
		return;
	end

	-- /clamit clear
	if (#args >= 2 and args[2]:any('clear')) then
		if (#args == 2) then
			clear_session();
		elseif (#args > 2) then
			if (args[3]:any('bucket')) then
				clear_bucket();
			elseif (args[3]:any('both')) then
				clear_bucket();
				clear_session();
			elseif (args[3]:any('session')) then
				clear_session();
			end
		end
		save_userdata();
		return;
	end

	-- /clamit add / remove
	if (#args >= 2 and args[2]:any('add','remove') and clamit.settings.general.advanced[1]) then
		if (#args == 2) then
			-- No item specified.
			add_message("You must specify an item to add or remove. You can use partial names or Item ID's to search with.");
			return
		end
		local this_add = true;
		if (args[2] == 'remove') then this_add = false; end
		add_remove_item(this_add,args[3]);
		save_settings();
		return;
	end

	-- /clamit search
	if (#args >= 2 and args[2]:any('search') and clamit.settings.general.advanced[1]) then
		if (args[3] ~= "" and args[3] ~= nil) then
			-- Something to search for...
			local this_count, this_result, this_exact = get_item_matches(args[3]); 
			if (this_count > 0) then
				-- Matches were found.
				add_message("Item search result(s):");
				-- Convert the results list, just so we can do the sorted list..
				local this_result_list = T { };
				for _, v in pairs(this_result) do
					this_result_list[v] = true;
				end
				-- Print the list.
				local disabled_count = 0;
				local total_count = 0;
				local this_disabled_text = "";
				local this_exact_text = "";
				for i = 1, data.items_count do
					if (this_result_list[data.items_sort[clamit.settings.general.display_language[1]][i]]) then
						total_count = total_count + 1;
						if (clamit.settings.items_data[data.items_sort[clamit.settings.general.display_language[1]][i]].disabled[1]) then
							this_disabled_text = chat.color1(68,"[Disabled] ");
							disabled_count = disabled_count + 1;
						else
							this_disabled_text = "";
						end
						if (this_exact == data.items_sort[clamit.settings.general.display_language[1]][i]) then this_exact_text = chat.color1(6,"[Exact Match] ");
						else this_exact_text = ""; end
						add_message("  " .. this_exact_text .. this_disabled_text .. chat.color1(2,data.items_data[data.items_sort[clamit.settings.general.display_language[1]][i]].name[clamit.settings.general.display_language[1]]) .. "  [Item ID: " .. tostring(data.items_sort[clamit.settings.general.display_language[1]][i]) .. "]");
					end
				end
				if (disabled_count > 0) then
					add_.message(tostring(total_count) .. " items found. (" .. tostring(disabled_count) .. " disabled)");
				else
					add_message(tostring(total_count) .. " items found.");
				end
			else
				-- No matches found.
			end
		else
			-- Nothing specified, so lets show a full list.
			add_message("List of potential clamming results:");
			local disabled_count = 0;
			for i = 1, data.items_count do
				if (clamit.settings.items_data[data.items_sort[clamit.settings.general.display_language[1]][i]].disabled[1]) then
					add_message("  " .. chat.color1(68,"[Disabled] ") .. chat.color1(2,data.items_data[data.items_sort[clamit.settings.general.display_language[1]][i]].name[clamit.settings.general.display_language[1]]) .. "  [Item ID: " .. tostring(data.items_sort[clamit.settings.general.display_language[1]][i]) .. "]");
					disabled_count = disabled_count + 1;
				else
					add_message("  " .. chat.color1(2,data.items_data[data.items_sort[clamit.settings.general.display_language[1]][i]].name[clamit.settings.general.display_language[1]]) .. "  [Item ID: " .. tostring(data.items_sort[clamit.settings.general.display_language[1]][i]) .. "]");
				end
			end
			if (disabled_count > 0) then
				add_message(tostring(data.items_count) .. " items found. (" .. tostring(disabled_count) .. " disabled)");
			else
				add_message(tostring(data.items_count) .. " items found.");
			end
		end
		return;
	end

	-- Save data
	if (#args >=2 and args[2] == 'save') then
		save_settings();
		save_statistics();
		save_userdata();
		add_message("Settings Saved.");
		return;
	end

	-- Load data
	if (#args >=2 and args[2] == 'save') then
		load_settings();
		load_statistics();
		load_userdata();
		add_message("Settings Loaded.");
		return;
	end

	-- Reset defaults
	if (#args >=2 and args[2] == 'defaults') then
		reset_defaults();
		add_message("Settings reset to default, statistics data not cleared.");
		return;
	end

	-- Statistics reset.
	if (#args == 5 and args[2] == 'please' and args[3] == 'reset' and args[4] == 'my' and args[5] == 'stats') then
		add_message("Ok, since you said please.");
		reset_statistics();
		return;
	end
	if (#args == 4 and args[2] == 'reset' and args[3] == 'my' and args[4] == 'stats') then
		add_message("You want to reset your statistics data?");
		if (clamit.statistics.items_count > 0) then
			if (clamit.statistics.items_count >= 10) then
				add_message("There's "..clamit.statistics.items_count.." items here, are you sure you want to clear them?");
			else
				add_message("There's only "..clamit.statistics.items_count.." item"..plural_s(clamit.statistics.items_count).." here, are you sure you want to clear them?");
			end
		else
			add_message(" ... There's nothing here?! Are you sure you want to clear it?");
		end
		add_message("...");
		add_message("Only if you say please! (/clamit please)");
		clamit.tracking.reset_my_stats = true;
		clamit.tracking.reset_my_stats_time = ashita.time.clock()['ms'];
		return;
	end
	if (#args == 2 and args[2] == 'please') then
		if (clamit.tracking.reset_my_stats) then
			local this_time_elapsed = math.floor((ashita.time.clock()['ms'] - clamit.tracking.reset_my_stats_time) / 1000);
			if (this_time_elapsed > 60) then
				-- timeout!
				add_message("What were we talking about again? (Timed out after 60s)");
				clamit.tracking.reset_my_stats = false;
				clamit.tracking.reset_my_stats_time = 0;
			else
				-- clear the stats!
				add_message("Ok, since you said please. Maybe you should have said it the first time though? (/clamit please reset my stats)");
				clamit.tracking.reset_my_stats = false;
				clamit.tracking.reset_my_stats_time = 0;
				reset_statistics();
			end
		else
			add_message("Please what?");
		end
		return;
	end

	-- Since we got to here, if wasn't something we've set, so show the help...
	show_command_list(true);
end);

--[[%%TEXT_IN%%--]]
ashita.events.register('text_in', 'text_in_callback1', function (e)
	-- Some quick checks to see if we even need to process this text...
	if (e.injected) then return; end -- We don't need to process stuff from other addons here, so skip it...
	if (not clamit.userstate.logged_in) then return; end -- User not logged in... how did we even get here?
	if (not clamit.userstate.purgonorgo) then return; end -- If we're not actually at Purgonorgo, we don't need to process any text, either...
	local this_mode = bit.band(e.mode,  0x000000FF); -- If we don't do this, we get a bunch of extra bits we don't need, which make it harder to figure out wth we've just been given.
	if (this_mode ~= 142 and this_mode ~= 150 and this_mode ~= 151 and this_mode ~= 121) then return; end -- Everything we need to process should be 142, 150 or 151, so if it's not, skip it. Seriously, this stops idiots from borking it up by saying the text lines themselves, AND NOBODY ELSE SEEMS TO CHECK THIS! -.-

	-- We do need to process it, so let's start with getting the input ready
	local this_message = e.message;
	this_message = string.lower(this_message); -- Make it all lowercase, easier to match text, and we're not needing to pull names for display - we've got those stored in the item data already.
	this_message = string.strip_colors(this_message); -- Take out the color coding, again makes it easier to match text.
	clamit.last_message = this_message; -- For debugging.

	-- Check a couple of things, and set a couple of variables we might use in more than one place.
	local this_start_time = ashita.time.clock()['ms'];
	local this_save_settings = false; -- We'll use this to see if we should save ONCE at the end of the function, instead of firing off a thousand file writes....
	local this_sound_override = false; -- Used for the 'I dug again after the bucket was full' easter-egg, so that we don't play the normal break or full sound later.
	local this_bucket_KI = check_bucket_ki(); -- Does the player have the clamming kit in their key items? -- Currently broken on HorizonXI's version of Ashita, so can't rely on it.
	local this_current_item = false; -- Set it to the item_id when we dig an item, then we can use it to update statistics on a break.
	--local this_has_hq_body = check_hq_body(); -- Clamming HQ body equipped?
	local this_has_hq_legs = check_hq_legs(); -- Clamming HQ legs equipped?
	local this_bucket_1 = get_bucket_capacity(1);
	local this_bucket_2 = get_bucket_capacity(2);
	local this_bucket_3 = get_bucket_capacity(3);
	local this_bucket_4 = get_bucket_capacity(4);

	-- Process the message to see what we're dealing with.
	local obtained_item_count, obtained_item =	string.match(this_message, data.text_searches.item_obtained[clamit.client_language]);			-- An item was obtained. Used to clear the waiting items flag.
	local clamming_skillup_1, clamming_skillup_2 = string.match(this_message, data.text_searches.clamming_skillup[clamit.client_language]);
	local clamming_new_bucket =					string.match(this_message, data.text_searches.clamming_new_bucket[clamit.client_language]);		-- Did we just get a new bucket?
	local clamming_dig_item =					string.match(this_message, data.text_searches.clamming_dig_item[clamit.client_language]);		-- Did we just dig an item? !! Part of the same entry as the break message if it goes overweight.
	local clamming_bucket_upgrade =				string.match(this_message, data.text_searches.clamming_bucket_upgrade[clamit.client_language]);	-- Did we just upgrade the bucket?
	local clamming_weight_check =				string.match(this_message, data.text_searches.clamming_weight_check[clamit.client_language]);	-- Did we just talk to the NPC and have her tell us how much weight is in the bucket?
	local clamming_empty_bucket =				string.match(this_message, data.text_searches.clamming_empty_bucket[clamit.client_language]);	-- Did we just talk to the NPC and have her tell us how much weight is in the bucket, but with an empty bucket?
	local clamming_bucket_turnin =				string.match(this_message, data.text_searches.clamming_bucket_turnin[clamit.client_language]);	-- Did we just turn in the bucket? !! Same message even if it's a broken bucket.
	local clamming_full_inventory =				string.match(this_message, data.text_searches.clamming_full_inventory[clamit.client_language]);	-- Did we turn in a bucket without enough inventory space?
	local clamming_overweight =					string.match(this_message, data.text_searches.clamming_overweight[clamit.client_language]);		-- Did the bucket just break from being overweight? !! Part of the same entry as the dig item message.
	local clamming_incident =					string.match(this_message, data.text_searches.clamming_incident[clamit.client_language]);		-- Did we just have an 'incident' with the top level bucket?
	local clamming_no_bucket =					string.match(this_message, data.text_searches.clamming_no_bucket[clamit.client_language]);		-- Did we talk to the NPC without a bucket?
	local clamming_toh_zonikki =				string.match(this_message, data.text_searches.clamming_toh_zonikki[clamit.client_language]);	-- Did we get this message from the bucket NPC? Just timer refresh, but could be used to verify some things. (new bucket, upgrade, weight checks, turnin)
	local clamming_dig_point_1 =				string.match(this_message, data.text_searches.clamming_dig_point_1[clamit.client_language]);	-- Did we hit the Clamming Point? Used to refresh the display timer.
	local clamming_dig_point_2 =				string.match(this_message, data.text_searches.clamming_dig_point_2[clamit.client_language]);	-- Did we hit the Clamming Point? Used to refresh the display timer.

	if (clamming_skillup_1 and clamming_skillup_2) then
		clamming_skillup_2 = tonumber(clamming_skillup_2);
		if (clamming_skillup_2) then
			clamit.userdata.tracking.clamming_skill = clamming_skillup_2;
			if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_1[1]) then
				clamit.userdata.tracking.bucket_mastery = 1;
			end
			if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_2[1]) then
				clamit.userdata.tracking.bucket_mastery = 2;
			end
			if (clamit.userdata.tracking.clamming_skill >= clamit.settings.general.bucket_mastery_3[1]) then
				clamit.userdata.tracking.bucket_mastery = 3;
			end
		end
	end

	-- Some data integrity stuff, because LUA doesn't dynamically deal with number/text mismatches, and everything we just pulled in is text, even if it looks like a number. At least the default nil check works. (ie 'if (something) then' works (mostly) regardless of data type).
	-- Number conversion - if it matched it'll try to convert to number, if not it'll convert to boolen false. If the conversion fails, it returns nil, which makes the 'if (clamming_whatever)' statement be false, making our easy check still function. (If the conversion fails, it means there was a problem and we don't want to try processing it anyway).
	if (obtained_item_count) then obtained_item_count = tonumber(obtained_item_count); else obtained_item_count = false; end -- Just using the existence of the message for tracking if there's items at the NPC still.
	if (clamming_bucket_upgrade) then clamming_bucket_upgrade = tonumber(clamming_bucket_upgrade); else clamming_bucket_upgrade = false; end -- Since we set the bucket capacity to this, we need to convert it so it doesn't have a fit with calculations later.
	if (clamming_weight_check) then clamming_weight_check = tonumber(clamming_weight_check); else clamming_weight_check = false; end -- Converting this to a number will never give us a false negative (zero), since we get a different message for an empty bucket.
	if (clamming_no_bucket) then clamming_no_bucket = tonumber(clamming_no_bucket); else clamming_no_bucket = false; end -- This should always be 500, unless a server modifies it. Luckily 'if (500)' still should count as 'if (true)', unless a server sets it to 0, which is pretty unlikely.
	-- Boolean conversion (true/false)
	if (clamming_new_bucket) then clamming_new_bucket = true; else clamming_new_bucket = false; end
	if (clamming_empty_bucket) then clamming_empty_bucket = true; else clamming_empty_bucket = false; end
	if (clamming_bucket_turnin) then clamming_bucket_turnin = true; else clamming_bucket_turnin = false; end
	if (clamming_full_inventory) then clamming_full_inventory = true; else clamming_full_inventory = false; end
	if (clamming_overweight) then clamming_overweight = true; else clamming_overweight = false; end
	if (clamming_incident) then clamming_incident = true; else clamming_incident = false; end
	if (clamming_toh_zonikki) then clamming_toh_zonikki = true; else clamming_toh_zonikki = false; end
	if (clamming_dig_point_1) then clamming_dig_point_1 = true; else clamming_dig_point_1 = false; end
	if (clamming_dig_point_2) then clamming_dig_point_2 = true; else clamming_dig_point_2 = false; end

	-- Full inventory stuff.
	if (clamming_full_inventory) then clamit.tracking.items_waiting = true; end -- Set the flag because we got the message.
	if (obtained_item_count) then clamit.tracking.items_waiting = false; end -- Clear the flag because we got items.


	-- Quick check of if we need to update the bucket status. Basically just error checking.
	if ((this_bucket_KI or clamming_empty_bucket) and not clamit.userdata.bucket.active) then
		clamit.userdata.bucket.active = true;
		add_message("Bucket set to active.",true);
	end

	-- Was it a dig action that would need us to start the dig timer?
	if (clamming_dig_item or clamming_overweight or clamming_incident) then
		clamit.settings.dig_timer.start_time = this_start_time;
		if (this_has_hq_legs or clamit.settings.general.server_horizonxi) then clamit.settings.dig_timer.duration = CLAMMING_POINT_TIMER_HQ;
		else clamit.settings.dig_timer.duration = CLAMMING_POINT_TIMER; end
	end

	-- Was it any kind of action that would need us to refresh the timeout for the display?
	if (clamming_new_bucket or clamming_dig_item or clamming_bucket_upgrade or clamming_weight_check or clamming_empty_bucket or clamming_bucket_turnin or clamming_overweight or clamming_incident or clamming_no_bucket or clamming_dig_point_1 or clamming_dig_point_2 or clamming_toh_zonikki) then
		clamit.tracking.last_action = this_start_time;
	end

	-- Was it any kind of action that means we should start a session if it's not already started?
	if (clamming_new_bucket or clamming_dig_item or clamming_bucket_upgrade or clamming_bucket_turnin or clamming_overweight or clamming_incident) then
		if (clamit.userdata.session.start_time == 0) then
			clamit.userdata.session.start_time = this_start_time;
		end
	end

	-- Process NPC telling us we have no bucket (and what the price is...)
	--if (clamming_no_bucket > 0) then
	if (clamming_no_bucket) then
		if (clamit.userdata.bucket.active) then
			clear_bucket();
			this_save_settings = true;
		end
		if (clamming_no_bucket ~= clamit.settings.general.server_bucket_price[1]) then
			-- I don't think this will ever actually change, but just in case...
			add_message("Server has different bucket price: " .. clamming_no_bucket .. "g.",true);
		end
	end

	-- Process NPC telling us the weight of the bucket contents
	--if (clamming_weight_check > 0) then
	if (clamming_weight_check) then
		local this_weight_changed = false;
		-- Can't be broken if it told us the weight
		clamit.userdata.bucket.broken = false;
		-- Check the bucket status
		if (not clamit.userdata.bucket.active) then
			-- Bucket not marked active, if it has weight on it already, we'll keep it if it matches, otherwise reset it before marking it active.
			if (clamming_weight_check ~= clamit.userdata.bucket.weight) then
				clear_bucket();
			end
			clamit.userdata.bucket.active = true;
			this_weight_changed = true;
		end
		-- Check the actual weight
		if (clamit.userdata.bucket.weight ~= clamming_weight_check) then
			clamit.userdata.bucket.weight = clamming_weight_check;
			this_weight_changed = true;
		end
		-- Check the capacity against the weight
		if (clamit.userdata.bucket.weight > clamit.userdata.bucket.capacity or clamit.userdata.bucket.capacity < this_bucket_1 or (clamit.userdata.bucket.capacity ~= this_bucket_1 and clamit.userdata.bucket.capacity ~= this_bucket_2 and clamit.userdata.bucket.capacity ~= this_bucket_3 and clamit.userdata.bucket.capacity ~= this_bucket_4)) then
			-- Weight is higher than capacity (even though it can't be broken to get here), or the capacity doesn't match the correct amounts.
			if (clamit.userdata.bucket.weight <= this_bucket_1) then
				clamit.userdata.bucket.capacity = this_bucket_1;
			elseif (clamit.userdata.bucket.weight > this_bucket_1 and clamit.userdata.bucket.weight <= this_bucket_2) then
				clamit.userdata.bucket.capacity = this_bucket_2;
			elseif (clamit.userdata.bucket.weight > this_bucket_2 and clamit.userdata.bucket.weight <= this_bucket_3) then
				clamit.userdata.bucket.capacity = this_bucket_3;
			elseif (clamit.userdata.bucket.weight > this_bucket_3 and clamit.userdata.bucket.weight <= this_bucket_4) then
				clamit.userdata.bucket.capacity = this_bucket_4;
			else
				-- Something is clearly wrong if it got here... let's just set it to default new bucket capacity.
				clamit.userdata.bucket.capacity = this_bucket_1;
			end
			this_weight_changed = true;
		end
		if (this_weight_changed) then add_message("Weight mismatch, updated bucket contents weight to: " .. clamming_weight_check .. "."); this_save_settings = true; end
		-- Check if we need to mention the capacity might be wrong.
		local this_new_diff = clamit.userdata.bucket.capacity - clamit.userdata.bucket.weight;
		if (this_weight_changed and this_new_diff >= 0 and this_new_diff <= CLAMMING_UPGRADE_WEIGHT) then
			add_message("Bucket capacity may not be accurate.");
		end
	end

	-- Process NPC saying bucket is empty
	if (clamming_empty_bucket) then
		-- Reset the bucket if we need to
		if (not clamit.userdata.bucket.active or clamit.userdata.bucket.weight > 0) then
			clear_bucket();
			clamit.userdata.bucket.active = true;
			this_save_settings = true;
		end
		if (clamit.userdata.bucket.weight == 0 or clamit.userdata.bucket.weight < clamit.userdata.bucket.capacity) then
		end
		if (clamit.userdata.bucket.capacity ~= this_bucket_1) then
			clamit.userdata.bucket.capacity = this_bucket_1;
			this_save_settings = true;
		end -- Since it's an empty bucket, capacity should be first bucket.
	end

	-- Process new bucket
	if (clamming_new_bucket) then
		clear_bucket();
		clamit.userdata.bucket.active = true;
		clamit.userdata.bucket.capacity = this_bucket_1;
		clamit.userdata.tracking.last_upgrade_weight = 0;
		-- Session
		clamit.userdata.session.buckets_count = clamit.userdata.session.buckets_count + 1;
		-- Statistics
		clamit.statistics.buckets_count = clamit.statistics.buckets_count + 1;
		this_save_settings = true;
	end

	-- Process bucket upgrade
	--if (clamming_bucket_upgrade ~= 0) then
	if (clamming_bucket_upgrade) then
		-- Error checking for someone setting a custom capacity that doesn't match...
		if (clamit.settings.general.server_bucket_capacity[1] ~= 50 and clamming_bucket_upgrade ~= this_bucket_2 and clamming_bucket_upgrade ~= this_bucket_3 and clamming_bucket_upgrade ~= this_bucket_4) then
			-- Capacity was wrong for the settings...
			add_message("Upgraded bucket doesn't match custom bucket capacity settings.");
			if (clamming_bucket_upgrade == 100 or clamming_bucket_upgrade == 150 or clamming_bucket_upgrade == 200) then
				-- There's a good chance the server is using default settings, so lets reset it to default.
				clamit.settings.general.server_bucket_capacity[1] = 50;
				add_message("Upgraded capacity matches default settings, resetting capacity to default (50).");
			end
		end
		clamit.userdata.tracking.last_upgrade_weight = clamit.userdata.bucket.weight;
		clamit.statistics.buckets_upgrades = clamit.statistics.buckets_upgrades + 1;
		-- Session
		clamit.userdata.session.buckets_upgrades = clamit.userdata.session.buckets_upgrades + 1;
		-- Actually set the new capacity
		clamit.userdata.bucket.capacity = clamming_bucket_upgrade;
		this_save_settings = true;
	end

	-- Process turn-in
	if (clamming_bucket_turnin) then
		process_turnin();
		clamit.userdata.tracking.last_upgrade_weight = 0;
		this_save_settings = true;
	end

	-- Process item dig
	local this_start_weight = clamit.userdata.bucket.weight;
	local this_start_weight_diff = clamit.userdata.bucket.capacity - clamit.userdata.bucket.weight;
	local this_weight_diff = 0;
	local this_item_unknown = false;
	if (clamming_dig_item) then
		if (data.items_lookup[clamming_dig_item] ~= nil) then
			local this_item = data.items_lookup[clamming_dig_item];
			this_current_item = this_item;
			process_item(this_item);
			this_weight_diff = clamit.userdata.bucket.capacity - clamit.userdata.bucket.weight;
			if (clamming_dig_item and this_weight_diff < 0 and not clamming_overweight and not clamming_incident and clamit.settings.general.server_horizonxi) then
				-- The bucket capacity has been exceeded, but there was no break message (which comes in the same input text as the dig message)
				if (clamit.userdata.bucket.capacity == clamit.settings.general.server_bucket_capacity[1]) then
					-- It was set as base capacity, so assume the character is at least level 10 clamming (double first bucket)
					if (clamit.userdata.tracking.bucket_mastery < 1) then clamit.userdata.tracking.bucket_mastery = 1; end
					if (clamit.userdata.tracking.clamming_skill < clamit.settings.general.bucket_mastery_1[1]) then clamit.userdata.tracking.clamming_skill = clamit.settings.general.bucket_mastery_1[1]; end
					add_message("Bucket weight exceeded standard bucket capacity without breaking. Assuming at least Lv10 Clamming Skill.");
					clamit.userdata.bucket.capacity = get_bucket_capacity(1);
				elseif (clamit.userdata.bucket.capacity == (clamit.settings.general.server_bucket_capacity[1] * 2)) then
					-- It was set to double base capacity, so assume the character is at least level 20 clamming (triple first bucket)
					if (clamit.userdata.tracking.bucket_mastery < 2) then clamit.userdata.tracking.bucket_mastery = 2; end
					if (clamit.userdata.tracking.clamming_skill < clamit.settings.general.bucket_mastery_2[1]) then clamit.userdata.tracking.clamming_skill = clamit.settings.general.bucket_mastery_2[1]; end
					add_message("Bucket weight exceeded Lv10 Clamming Skill bucket capacity without breaking. Assuming at least Lv20 Clamming Skill.");
					clamit.userdata.bucket.capacity = get_bucket_capacity(1);
				elseif (clamit.userdata.bucket.capacity == (clamit.settings.general.server_bucket_capacity[1] * 3)) then
					-- It was set to triple base capacity, so assume the character is at least level 30 clamming (quadruple first bucket)
					if (clamit.userdata.tracking.bucket_mastery < 3) then clamit.userdata.tracking.bucket_mastery = 3; end
					if (clamit.userdata.tracking.clamming_skill < clamit.settings.general.bucket_mastery_3[1]) then clamit.userdata.tracking.clamming_skill = clamit.settings.general.bucket_mastery_3[1]; end
					add_message("Bucket weight exceeded Lv20 Clamming Skill bucket capacity without breaking. Assuming at least Lv30 Clamming Skill.");
					clamit.userdata.bucket.capacity = get_bucket_capacity(1);
				elseif (clamit.userdata.bucket.capacity == (clamit.settings.general.server_bucket_capacity[1] * 4)) then
					-- Probably shouldn't get here, though we haven't confirmed if it breaks 200 with higher levels.
				end
				
			else
				if (this_start_weight_diff <= CLAMMING_UPGRADE_WEIGHT) then
					-- Bucket was 'full' before digging. Genius.
					if (this_weight_diff < 0) then
						-- Bucket broke.
						if (not this_sound_override) then
							play_haha();
							this_sound_override = true;
							add_message("You dug again after the bucket was already full... and " .. chat.error("FAILED") .. "!",true);
						end
						clamit.statistics.just_one_oops = clamit.statistics.just_one_oops + 1;
					elseif (this_weight_diff >= 0 and this_weight_diff <= CLAMMING_UPGRADE_WEIGHT) then -- Probably don't need to check the
						-- Bucket is 'full' still. Lucky.
						if (not this_sound_override) then
							play_wow();
							this_sound_override = true;
							add_message("You dug again after the bucket was already full... and " .. chat.success("SUCCEDED") .. "!",true);
						end
						clamit.statistics.just_one_more = clamit.statistics.just_one_more + 1;
					end
				else
					if (this_item == 1311 and this_weight_diff > 0) then
						-- Got an Oxblood, and it didn't break the bucket. (Bucket break on Oxblood would be caught in the dug-with-full-bucket section).
						if (not this_sound_override) then
							play_wow();
							this_sound_override = true;
							add_message("Yay! Money! "..chat.color(chat.colors.Magenta,clamit.settings.items_data[1311].name[clamit.settings.general.display_language[1]]) .. "+1!",true);
						end
					else
						if (this_weight_diff >= 0 and this_weight_diff <= CLAMMING_UPGRADE_WEIGHT) then
							-- Bucket is 'full'.
							if (not this_sound_override) then
								play_bucket_full();
								this_sound_override = true;
							end
						end
					end
				end
			end
			this_save_settings = true;
		else
			-- Unknown item.
			add_message("Unknown item found: " .. chat.error(clamming_dig_item) .. ".",true);
			this_item_unknown = true;
		end
	end


	-- Process break / incident
	if (clamming_overweight or clamming_incident) then
		-- The only thing we need to do differently for an incident is add the incident statistic
		if (clamming_incident) then
			clamit.statistics.buckets_incidents = clamit.statistics.buckets_incidents + 1;
			clamit.userdata.bucket.break_incident = true;
		else
		-- Not an incident break, so record what broke the bucket
			clamit.statistics.items_data[this_current_item].breaks = clamit.statistics.items_data[this_current_item].breaks + 1;
			clamit.userdata.bucket.break_item = this_current_item;
			clamit.userdata.bucket.break_value = contents_value(clamit.userdata.bucket.contents);
		end
		process_break(false);
		clamit.userdata.tracking.last_upgrade_weight = 0;
		-- Play the break sounder if there wasn't already a sound played for it.
		if (not this_sound_override) then play_bucket_break(); end
		this_save_settings = true;
	end


	if (this_save_settings) then
		save_settings();
		save_statistics();
		save_userdata();
	end
end);

--[[%%RENDER_FANCYBG%%--]]
function draw_fancy_background(noframe,override_bg,override_frame)
	local draw_list = imgui.GetWindowDrawList();
	local win_pos_x, win_pos_y = imgui.GetWindowPos();
	local win_size_x, win_size_y = imgui.GetWindowSize();
	local this_theme = clamit.settings.display.bucket.fancy_bg[1];
	if (clamit.settings.display.bucket.fancy_bg[1] < 1 or clamit.settings.display.bucket.fancy_bg[1] > 8) then this_theme = 1; end
	local this_frame = this_theme;
	if (clamit.settings.display.bucket.fancy_bg_frame_enabled[1]) then this_frame = clamit.settings.display.bucket.fancy_bg_frame[1]; end
	if (this_frame < 1 or this_frame > 8) then this_frame = 1; end
	override_bg = tonumber(override_bg);
	if (override_bg ~= nil and override_bg >= 1 and override_bg <= 8) then this_theme = override_bg; end
	override_frame = tonumber(override_frame);
	if (override_frame ~= nil and override_frame >= 1 and override_frame <= 8) then this_frame = override_frame; end
	local this_opacity = 0xFFFFFFFF;
	if (not clamit.settings.display.bucket.fancy_bg_opaque[1]) then this_opacity = clamit.window_bg[this_theme].opacity; end
	-- Tile the background
	for y = 0, win_size_y, clamit.window_bg[this_theme].bg.height do
		for x = 0, win_size_x, clamit.window_bg[this_theme].bg.width do
			local start_x = win_pos_x + x;
			local start_y = win_pos_y + y;
			local stop_x = start_x + clamit.window_bg[this_theme].bg.width;
			local stop_y = start_y + clamit.window_bg[this_theme].bg.height;
			if stop_x > win_pos_x + win_size_x then stop_x = win_pos_x + win_size_x; end
			if stop_y > win_pos_y + win_size_y then stop_y = win_pos_y + win_size_y; end
			local uv_x = (stop_x - start_x) / clamit.window_bg[this_theme].bg.width;
			local uv_y = (stop_y - start_y) / clamit.window_bg[this_theme].bg.height;
			draw_list:AddImage(clamit.window_bg[this_theme].bg.pointer, {start_x, start_y}, {stop_x, stop_y}, {0.0, 0.0}, {uv_x, uv_y}, this_opacity);
		end
	end
	if (not noframe) then
		if (clamit.window_bg[this_frame].stretch_side) then
			-- Draw stretched top
			draw_list:AddImage(clamit.window_bg[this_frame].top.pointer, {win_pos_x + clamit.window_bg[this_frame].tl.width, win_pos_y}, {win_pos_x + win_size_x - clamit.window_bg[this_frame].tr.width, win_pos_y + clamit.window_bg[this_frame].top.height}, {0.0, 0.0}, {1, 1}); -- uv_x/y unnecessary since we're stretching.
			-- Draw stretched bottom
			draw_list:AddImage(clamit.window_bg[this_frame].bottom.pointer, {win_pos_x + clamit.window_bg[this_frame].bl.width, win_pos_y + win_size_y - clamit.window_bg[this_frame].bottom.height}, {win_pos_x + win_size_x - clamit.window_bg[this_frame].br.width, win_pos_y + win_size_y}, {0.0, 0.0}, {1, 1}); -- uv_x/y unnecessary since we're stretching.
			-- Draw stretched left
			draw_list:AddImage(clamit.window_bg[this_frame].left.pointer, {win_pos_x, win_pos_y + clamit.window_bg[this_frame].tl.height}, {win_pos_x + clamit.window_bg[this_frame].left.width, win_pos_y + win_size_y - clamit.window_bg[this_frame].bl.height}, {0.0, 0.0}, {1, 1}); -- uv_x/y unnecessary since we're stretching.
			-- Draw stretched right
			draw_list:AddImage(clamit.window_bg[this_frame].right.pointer, {win_pos_x + win_size_x - clamit.window_bg[this_frame].right.width, win_pos_y + clamit.window_bg[this_frame].tr.height}, {win_pos_x + win_size_x, win_pos_y + win_size_y - clamit.window_bg[this_frame].br.height}, {0.0, 0.0}, {1, 1}); -- uv_x/y unnecessary since we're stretching.
		else
			-- Draw tiled top
			for x = clamit.window_bg[this_frame].tl.width, (win_size_x-clamit.window_bg[this_frame].tr.width), clamit.window_bg[this_frame].top.width do
				local start_x = win_pos_x + x;
				local start_y = win_pos_y;
				local stop_x = start_x + clamit.window_bg[this_frame].top.width;
				local stop_y = start_y + clamit.window_bg[this_frame].top.height;
				if (stop_x > (win_pos_x + win_size_x - clamit.window_bg[this_frame].tr.width)) then stop_x = win_pos_x + win_size_x - clamit.window_bg[this_frame].tr.width; end
				local uv_x = (stop_x - start_x) / clamit.window_bg[this_frame].top.width;
				local uv_y = 1; -- Shouldn't need to do anything with this, since it's only one row.
				draw_list:AddImage(clamit.window_bg[this_frame].top.pointer, {start_x, start_y}, {stop_x, stop_y}, {0.0, 0.0}, {uv_x, uv_y});
			end
			-- Draw tiled bottom
			for x = clamit.window_bg[this_frame].bl.width, (win_size_x-clamit.window_bg[this_frame].br.width), clamit.window_bg[this_frame].bottom.width do
				local start_x = win_pos_x + x;
				local start_y = win_pos_y + win_size_y - clamit.window_bg[this_frame].bottom.height;
				local stop_x = start_x + clamit.window_bg[this_frame].bottom.width;
				local stop_y = start_y + clamit.window_bg[this_frame].bottom.height;
				if (stop_x > (win_pos_x + win_size_x - clamit.window_bg[this_frame].br.width)) then stop_x = win_pos_x + win_size_x - clamit.window_bg[this_frame].br.width; end
				local uv_x = (stop_x - start_x) / clamit.window_bg[this_frame].bottom.width;
				local uv_y = 1; -- Shouldn't need to do anything with this, since it's only one row.
				draw_list:AddImage(clamit.window_bg[this_frame].bottom.pointer, {start_x, start_y}, {stop_x, stop_y}, {0.0, 0.0}, {uv_x, uv_y});
			end
			-- Draw tiled left
			for y = clamit.window_bg[this_frame].tl.height, (win_size_y-clamit.window_bg[this_frame].bl.height), clamit.window_bg[this_frame].left.height do
				local start_x = win_pos_x;
				local start_y = win_pos_y + y;
				local stop_x = start_x + clamit.window_bg[this_frame].left.width;
				local stop_y = start_y + clamit.window_bg[this_frame].left.height;
				if (stop_y > (win_pos_y + win_size_y - clamit.window_bg[this_frame].bl.height)) then stop_y = win_pos_y + win_size_y - clamit.window_bg[this_frame].bl.height; end
				local uv_x = 1; -- Shouldn't need to do anything with this, since it's only one column.
				local uv_y = (stop_y - start_y) / clamit.window_bg[this_frame].left.height;
				draw_list:AddImage(clamit.window_bg[this_frame].left.pointer, {start_x, start_y}, {stop_x, stop_y}, {0.0, 0.0}, {uv_x, uv_y});
			end
			-- Draw tiled right
			for y = clamit.window_bg[this_frame].tr.height, (win_size_y-clamit.window_bg[this_frame].br.height), clamit.window_bg[this_frame].right.height do
				local start_x = win_pos_x + win_size_x - clamit.window_bg[this_frame].right.width;
				local start_y = win_pos_y + y;
				local stop_x = start_x + clamit.window_bg[this_frame].right.width;
				local stop_y = start_y + clamit.window_bg[this_frame].right.height;
				if (stop_y > (win_pos_y + win_size_y - clamit.window_bg[this_frame].br.height)) then stop_y = win_pos_y + win_size_y - clamit.window_bg[this_frame].br.height; end -- shouldn't need to worry about this, since we're only doing one row.
				local uv_x = 1; -- Shouldn't need to do anything with this, since it's only one column.
				local uv_y = (stop_y - start_y) / clamit.window_bg[this_frame].right.height;
				draw_list:AddImage(clamit.window_bg[this_frame].right.pointer, {start_x, start_y}, {stop_x, stop_y}, {0.0, 0.0}, {uv_x, uv_y});
			end
		end
		-- Draw corners.
		draw_list:AddImage(clamit.window_bg[this_frame].tl.pointer, {win_pos_x, win_pos_y}, {win_pos_x + clamit.window_bg[this_frame].tl.width, win_pos_y + clamit.window_bg[this_frame].tl.height}, {0.0, 0.0}, {1, 1});
		draw_list:AddImage(clamit.window_bg[this_frame].tr.pointer, {win_pos_x + win_size_x - clamit.window_bg[this_frame].tr.width, win_pos_y}, {win_pos_x + win_size_x, win_pos_y + clamit.window_bg[this_frame].tr.height}, {0.0, 0.0}, {1, 1});
		draw_list:AddImage(clamit.window_bg[this_frame].bl.pointer, {win_pos_x, win_pos_y + win_size_y - clamit.window_bg[this_frame].bl.height}, {win_pos_x + clamit.window_bg[this_frame].bl.width, win_pos_y + win_size_y}, {0.0, 0.0}, {1, 1});
		draw_list:AddImage(clamit.window_bg[this_frame].br.pointer, {win_pos_x + win_size_x - clamit.window_bg[this_frame].br.width, win_pos_y + win_size_y - clamit.window_bg[this_frame].br.height}, {win_pos_x + win_size_x, win_pos_y + win_size_y}, {0.0, 0.0}, {1, 1});
	end
end

--[[%%RENDER_CONFIG%%--]]
function render_config_general()
	imgui.SeparatorText("General");
		--
		imgui.Checkbox("##GVerb",clamit.settings.general.verbose);
		imgui.SameLine();
		imgui.Text("Verbose.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Lots of annoying messages in chat about things that happened.");
		end
		--
		imgui.Checkbox("##GNIM",clamit.settings.general.new_item_msg);
		imgui.SameLine();
		imgui.Text("New item notices.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Show a message when you dig up an item you haven't seen before. (Not unknown, just unseen by you).");
		end
		--
		imgui.Checkbox("##GCDTCD",clamit.settings.dig_timer.count_up);
		imgui.SameLine();
		imgui.Text("Dig timer counts up.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("The dig timer counts up, instead of down.\n(But why?)");
		end
		--
		imgui.SeparatorText("Sessions");
		--
		imgui.Text();
		imgui.ShowHelp("Turning both of these off will leave clearing the Session to be manual (this config menu or command line) only.");
		--
		imgui.Checkbox("##GCNSA",clamit.settings.general.start_session_arrive);
		imgui.SameLine();
		imgui.Text("Start Session on arrival.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Start a Session upon arriving at Purgonorgo Island (If there isn't one already active).\nLogging in at Purgonorgo Island counts as arriving for the setting.");
		end
		--
		imgui.Checkbox("##GCESD",clamit.settings.general.end_session_leave);
		imgui.SameLine();
		imgui.Text("End Session on departure.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("End / Clear the Session when leaving Purgonorgo Island (So long as one is active).\nLogging out counts as leaving for this setting.");
		end
		--
		imgui.SeparatorText("Advanced Options");
		--
		imgui.Checkbox("##GAdv",clamit.settings.general.advanced);
		imgui.SameLine();
		imgui.Text("Advanced.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Various advanced settings options.");
		end
		--
		if (clamit.settings.general.advanced[1]) then
			--
			imgui.Checkbox("##GCASItems",clamit.settings.general.server_disables_items);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("This is an advanced setting, be careful about changing it!");
			end
			imgui.SameLine();
			imgui.Text("Items disabled.");
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("The current server disables some items.");
			end
			--
			imgui.SetNextItemWidth(50.0)
			imgui.InputInt("##GBCost",clamit.settings.general.server_bucket_price,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("This is an advanced setting, be careful about changing it!");
			end
			if (not clamit.settings.general.server_bucket_price[1]) then
				clamit.settings.general.server_bucket_price[1] = 500;
			elseif (clamit.settings.general.server_bucket_price[1] > 10000) then
				clamit.settings.general.server_bucket_price[1] = 10000;
			elseif (clamit.settings.general.server_bucket_price[1] < 1) then
				clamit.settings.general.server_bucket_price[1] = 1;
			end
			imgui.SameLine();
			imgui.Text("Bucket price.");
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("The price to purchase a bucket.\n Default: 500.");
			end
			--
			imgui.SetNextItemWidth(50.0)
			imgui.InputInt("##GBCapacity",clamit.settings.general.server_bucket_capacity,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("This is an advanced setting, be careful about changing it!");
			end
			if (not clamit.settings.general.server_bucket_capacity[1]) then
				clamit.settings.general.server_bucket_capacity[1] = 50;
			elseif (clamit.settings.general.server_bucket_capacity[1] > 1000) then
				clamit.settings.general.server_bucket_capacity[1] = 1000;
			elseif (clamit.settings.general.server_bucket_capacity[1] < 1) then
				clamit.settings.general.server_bucket_capacity[1] = 1;
			end
			imgui.SameLine();
			imgui.Text("Bucket weight.");
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("How much weight in each bucket.\nDefault: 50.");
			end
			--
			imgui.Separator();
			--
			imgui.SetNextItemWidth(50.0)
			imgui.InputInt("##GBM_1",clamit.settings.general.bucket_mastery_1,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("This is an advanced setting, be careful about changing it!");
			end
			if (not clamit.settings.general.bucket_mastery_1[1]) then
				clamit.settings.general.bucket_mastery_1[1] = 50;
			elseif (clamit.settings.general.bucket_mastery_1[1] > 1000) then
				clamit.settings.general.bucket_mastery_1[1] = 1000;
			elseif (clamit.settings.general.bucket_mastery_1[1] < 1) then
				clamit.settings.general.bucket_mastery_1[1] = 1;
			end
			imgui.SameLine();
			imgui.Text("Bucket Mastery I.");
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("Clamming Skill level needed for Bucket Mastery I.");
			end
			--
			imgui.SetNextItemWidth(50.0)
			imgui.InputInt("##GBM_2",clamit.settings.general.bucket_mastery_2,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("This is an advanced setting, be careful about changing it!");
			end
			if (not clamit.settings.general.bucket_mastery_2[1]) then
				clamit.settings.general.bucket_mastery_2[1] = 50;
			elseif (clamit.settings.general.bucket_mastery_2[1] > 1000) then
				clamit.settings.general.bucket_mastery_2[1] = 1000;
			elseif (clamit.settings.general.bucket_mastery_2[1] < 1) then
				clamit.settings.general.bucket_mastery_2[1] = 1;
			end
			imgui.SameLine();
			imgui.Text("Bucket Mastery II.");
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("Clamming Skill level needed for Bucket Mastery II.");
			end
			--
			imgui.SetNextItemWidth(50.0)
			imgui.InputInt("##GBM_3",clamit.settings.general.bucket_mastery_3,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("This is an advanced setting, be careful about changing it!");
			end
			if (not clamit.settings.general.bucket_mastery_3[1]) then
				clamit.settings.general.bucket_mastery_3[1] = 50;
			elseif (clamit.settings.general.bucket_mastery_3[1] > 1000) then
				clamit.settings.general.bucket_mastery_3[1] = 1000;
			elseif (clamit.settings.general.bucket_mastery_3[1] < 1) then
				clamit.settings.general.bucket_mastery_3[1] = 1;
			end
			imgui.SameLine();
			imgui.Text("Bucket Mastery III.");
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("Clamming Skill level needed for Bucket Mastery III.");
			end
			--
			imgui.SeparatorText("???");
			--imgui.SetNextItemWidth(150.0)
			imgui.Checkbox("##GDEE",clamit.settings.general.easter_eggs);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("This is an advanced setting, be careful about changing it!");
			end
			imgui.SameLine();
			imgui.Text("???");
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("???");
			end
		end
end
function render_config_display()
	imgui.SeparatorText("Bucket Window");
	if (imgui.BeginTable("##ConfigBodyDisplayFancyBG", 2, bit.bor(ImGuiTableFlags_None))) then
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed);
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthStretch);
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Checkbox("##CCGOutOfArea",clamit.settings.display.bucket.show_out_of_area)
		imgui.SameLine();
		imgui.Text("Show out of area.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Show the bucket window outside of Bibiki Bay, even when the config window is closed.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Checkbox("##CCBWAShow",clamit.settings.display.bucket.show_always);
		imgui.SameLine();
		imgui.Text("Always show.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Always show the bucket window in Bibiki Bay.\nIgnores the timeout.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CCBWTime",clamit.settings.display.bucket.timeout,0);
		imgui.SameLine();
		imgui.Text("Bucket window timeout.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("How long (in seconds) before the bucket window should automatically close.\nDefault: 600 (10 Minutes).");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Checkbox("##CCBWBSub",clamit.settings.display.bucket.subtract_bucket_price);
		imgui.SameLine();
		imgui.Text("Subtract bucket cost.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Automatically subtract the bucket cost(s) from the bucket and session values.");
		end
		imgui.TableNextColumn();
		imgui.Checkbox("##CCBWVVLow",clamit.settings.display.bucket.world_vendor_values);
		imgui.SameLine();
		imgui.Text("Use world values.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Use world vendor prices to calculate values.\nBibiki Bay vendors count as world vendors.\nIf disabled, it will use the max town prices.\n(Fame 4+ for max town prices).");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Checkbox("##CCBWSStats",clamit.settings.display.bucket.session_extras);
		imgui.SameLine();
		imgui.Text("Session extras.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Show the item and bucket counts in the session section of the bucket window.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Checkbox("##CCUFBg",clamit.settings.display.bucket.fancy_bg_enabled);
		imgui.SameLine();
		imgui.Text("Use fancy background.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Use a fancy background for the bucket window.\n(Numbers correspond to game window types).");
		end
		imgui.TableNextColumn();
		imgui.Checkbox("##CCUFBgFr",clamit.settings.display.bucket.fancy_bg_frame_enabled);
		imgui.SameLine();
		imgui.Text("Use alternate frame.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Use a different fancy background's frame for the bucket window.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(150.0)
		if (imgui.BeginCombo("##CCFBg","Window Type "..clamit.settings.display.bucket.fancy_bg[1])) then
			for i = 1, 8 do
				local is_selected = i == clamit.settings.display.bucket.fancy_bg[1];
				if (imgui.Selectable("Window Type "..i , is_selected)) then
					clamit.settings.display.bucket.fancy_bg[1] = i;
				end
				if (is_selected) then imgui.SetItemDefaultFocus(); end
			end
			imgui.EndCombo();
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(150.0)
		if (imgui.BeginCombo("##CCFBgF","Frame Type "..clamit.settings.display.bucket.fancy_bg_frame[1])) then
			for i = 1, 8 do
				local is_selected = i == clamit.settings.display.bucket.fancy_bg_frame[1];
				if (imgui.Selectable("Frame Type "..i , is_selected)) then
					clamit.settings.display.bucket.fancy_bg_frame[1] = i;
				end
				if (is_selected) then imgui.SetItemDefaultFocus(); end
			end
			imgui.EndCombo();
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Checkbox("##CCBWFBGOp",clamit.settings.display.bucket.fancy_bg_opaque);
		imgui.SameLine();
		imgui.Text("Opaque.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Make the see-through window types not see-through.");
		end
		--
		imgui.EndTable();
	end
	--
	imgui.SeparatorText("Font Colours");
	--
	imgui.SetNextItemWidth(125.0)
	imgui.ColorEdit3("##CDDDef",clamit.settings.display.colorset.default);
	imgui.SameLine();
	imgui.TextColored(clamit.settings.display.colorset.default,"Default.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("The default font color.\nValues and Weights will fallback to this color.");
	end
	--
	imgui.SetNextItemWidth(125.0)
	imgui.ColorEdit3("##CDDDis",clamit.settings.display.colorset.disabled);
	imgui.SameLine();
	imgui.TextColored(clamit.settings.display.colorset.disabled,"Disabled.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("For disabled or otherwise inactive items.");
	end
	--
	imgui.SetNextItemWidth(125.0)
	imgui.ColorEdit3("##CDDBro",clamit.settings.display.colorset.broken);
	imgui.SameLine();
	imgui.TextColored(clamit.settings.display.colorset.broken,"Broken.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("For broken bucket, or other problems/errors.");
	end
	--
	imgui.SetNextItemWidth(125.0)
	imgui.ColorEdit3("##CDDDig",clamit.settings.display.colorset.dig);
	imgui.SameLine();
	imgui.TextColored(clamit.settings.display.colorset.dig,"Dig timer.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("For the dig timer display.");
	end
	--
	if (imgui.BeginTable("##ConfigBodyDisplayWeights", 2, bit.bor(ImGuiTableFlags_None))) then
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed);
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthStretch);
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SeparatorText("Font Colours: Weights");
		imgui.TableNextColumn();
		imgui.SeparatorText("Thresholds");
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDWvl",clamit.settings.display.colorset.w_vlow);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.w_vlow,"Very low.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For very low break chances.\n(When an Igneous Rock will break the bucket - also default color on HorizonXI since it disables Igneous Rock).");
		end
		imgui.TableNextColumn();
		if (clamit.settings.general.advanced[1]) then
			imgui.SetNextItemWidth(30.0)
			imgui.InputInt("##CDTWvlow",clamit.settings.thresholds.w_vlow,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Very low' color will be used when the bucket weight remaining is less than this.\nDefault: 35 (Igneous Rock).\nOn HorizonXI this color will also be used if the weight is greater than this.\nThis is an advanced setting, be careful about changing it!");
			end
		else
			if (clamit.settings.thresholds.w_enabled[1]) then
				imgui.TextColored(clamit.settings.display.colorset.w_vlow,clamit.settings.thresholds.w_vlow[1]);
			else
				imgui.Text(clamit.settings.thresholds.w_vlow[1]);
			end
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Very low' color will be used when the bucket weight remaining is less than this.\nDefault: 35 (Igneous Rock).\nOn HorizonXI this color will also be used if the weight is greater than this.");
			end
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDWlow",clamit.settings.display.colorset.w_low);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.w_low,"Low.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For low break chance.\n(When a Tropical Clam will break the bucket).");
		end
		imgui.TableNextColumn();
		if (clamit.settings.general.advanced[1]) then
			imgui.SetNextItemWidth(30.0)
			imgui.InputInt("##CDTWlow",clamit.settings.thresholds.w_low,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Low' color will be used when the bucket weight remaining is less than this.\nDefault: 20 (Tropical Clam).\nThis is an advanced setting, be careful about changing it!");
			end
		else
			if (clamit.settings.thresholds.w_enabled[1]) then
				imgui.TextColored(clamit.settings.display.colorset.w_low,clamit.settings.thresholds.w_low[1]);
			else
				imgui.Text(clamit.settings.thresholds.w_low[1]);
			end
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Low' color will be used when the bucket weight remaining is less than this.\nDefault: 20 (Tropical Clam).");
			end
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDWmid",clamit.settings.display.colorset.w_mid);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.w_mid,"Medium.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For medium break chance.\n(When a Jacknife will break the bucket).");
		end
		imgui.TableNextColumn();
		if (clamit.settings.general.advanced[1]) then
			imgui.SetNextItemWidth(30.0)
			imgui.InputInt("##CDTWmid",clamit.settings.thresholds.w_mid,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Medium' color will be used when the bucket weight remaining is less than this.\nDefault: 11 (Jacknife).\nThis is an advanced setting, be careful about changing it!");
			end
		else
			if (clamit.settings.thresholds.w_enabled[1]) then
				imgui.TextColored(clamit.settings.display.colorset.w_mid,clamit.settings.thresholds.w_mid[1]);
			else
				imgui.Text(clamit.settings.thresholds.w_mid[1]);
			end
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Medium' color will be used when the bucket weight remaining is less than this.\nDefault: 11 (Jacknife).");
			end
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDWhigh",clamit.settings.display.colorset.w_high);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.w_high,"High.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For high break chance.\n(When a Pebble or White Sand will break the bucket).");
		end
		imgui.TableNextColumn();
		if (clamit.settings.general.advanced[1]) then
			imgui.SetNextItemWidth(30.0)
			imgui.InputInt("##CDTWhigh",clamit.settings.thresholds.w_high,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'High' color will be used when the bucket weight remaining is less than this.\nDefault: 7 (Pebble and White Sand).\nThis is an advanced setting, be careful about changing it!");
			end
		else
			if (clamit.settings.thresholds.w_enabled[1]) then
				imgui.TextColored(clamit.settings.display.colorset.w_high,clamit.settings.thresholds.w_high[1]);
			else
				imgui.Text(clamit.settings.thresholds.w_high[1]);
			end
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'High' color will be used when the bucket weight remaining is less than this.\nDefault: 7 (Pebble and White Sand).");
			end
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDWfull",clamit.settings.display.colorset.w_full);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.w_full,"Full.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For when the bucket counts as full.");
		end
		imgui.TableNextColumn();
		if (clamit.settings.general.advanced[1]) then
			imgui.SetNextItemWidth(30.0)
			imgui.InputInt("##CDTWfull",clamit.settings.thresholds.w_full,0);
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Full' color will be used when the bucket weight remaining is less then or equal to this.\nDeafult: 5.\nThis is an advanced setting, be careful about changing it!");
			end
		else
			if (clamit.settings.thresholds.w_enabled[1]) then
				imgui.TextColored(clamit.settings.display.colorset.w_full,clamit.settings.thresholds.w_full[1]);
			else
				imgui.Text(clamit.settings.thresholds.w_full[1]);
			end
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("'Full' color will be used when the bucket weight remaining is less then or equal to this.\nDeafult: 5.");
			end
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.TableNextColumn();
		imgui.Checkbox("##CDWEn",clamit.settings.thresholds.w_enabled);
		imgui.SameLine();
		imgui.Text("Enabled.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Use these text colors based on weight values.");
		end
		--
		imgui.EndTable();
	end
	--
	if (imgui.BeginTable("##ConfigBodyColorsValues", 4, bit.bor(ImGuiTableFlags_None))) then
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed);
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed);
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed);
		imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthStretch);
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SeparatorText("Font Colours: Values");
		imgui.TableNextColumn();
		imgui.SeparatorText("Items");
		imgui.TableNextColumn();
		imgui.SeparatorText("Bucket");
		imgui.TableNextColumn();
		imgui.SeparatorText("Session");
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDVneg",clamit.settings.display.colorset.v_neg);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.v_neg,"Negative.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For negative values.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		--imgui.InputInt("##CDTVineg",clamit.settings.thresholds.v_i_neg,0);
		imgui.Text("0");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Negative' color will be used for items with values less than zero.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.Text("0");
		--imgui.InputInt("##CDTVbneg",clamit.settings.thresholds.v_b_neg,0);
		imgui.SameLine();
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Negative' color will be used for buckets with values less than zero.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.Text("0");
		--imgui.InputInt("##CDTVsneg",clamit.settings.thresholds.v_s_neg,0);
		imgui.SameLine();
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Negative' color will be used for sessions with values less than zero.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDVvlow",clamit.settings.display.colorset.v_vlow);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.v_vlow,"Very low.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For very low value.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVivlow",clamit.settings.thresholds.v_i_vlow,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Very low' color will be use for items with values less than this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVbvlow",clamit.settings.thresholds.v_b_vlow,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Very low' color will be used for buckets with values less than this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(60.0)
		imgui.InputInt("##CDTVsvlow",clamit.settings.thresholds.v_s_vlow,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Very low' color will be used for sessions with values less than this.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDVlow",clamit.settings.display.colorset.v_low);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.v_low,"Low.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For low tier values.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVilow",clamit.settings.thresholds.v_i_low,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Low' color will be use for items with values greater than or equal to this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVblow",clamit.settings.thresholds.v_b_low,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Low' color will be used for buckets with values greater than or equal to this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(60.0)
		imgui.InputInt("##CDTVslow",clamit.settings.thresholds.v_s_low,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Low' color will be used for sessions with values greater than or equal to this.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDVmid",clamit.settings.display.colorset.v_mid);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.v_mid,"Medium.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For mid tier values.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVimid",clamit.settings.thresholds.v_i_mid,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Medium' color will be use for items with values greater than or equal to this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVbmid",clamit.settings.thresholds.v_b_mid,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Medium' color will be used for buckets with values greater than or equal to this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(60.0)
		imgui.InputInt("##CDTVsmid",clamit.settings.thresholds.v_s_mid,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'Medium' color will be used for sessions with values greater than or equal to this.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(125.0)
		imgui.ColorEdit3("##CDDVhigh",clamit.settings.display.colorset.v_high);
		imgui.SameLine();
		imgui.TextColored(clamit.settings.display.colorset.v_high,"High.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("For high tier values.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVihigh",clamit.settings.thresholds.v_i_high,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'High' color will be use for items with values greater than or equal to this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(50.0)
		imgui.InputInt("##CDTVbhigh",clamit.settings.thresholds.v_b_high,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'High' color will be used for buckets with values greater than or equal to this.");
		end
		imgui.TableNextColumn();
		imgui.SetNextItemWidth(60.0)
		imgui.InputInt("##CDTVshigh",clamit.settings.thresholds.v_s_high,0);
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("'High' color will be used for sessions with values greater than or equal to this.");
		end
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.TableNextColumn();
		imgui.Checkbox("##CDVIEn",clamit.settings.thresholds.v_i_enabled);
		imgui.SameLine();
		imgui.Text("Enabled.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Use these text colors based on item values.");
		end
		imgui.TableNextColumn();
		imgui.Checkbox("##CDVBEn",clamit.settings.thresholds.v_b_enabled);
		imgui.SameLine();
		imgui.Text("Enabled.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Use these text colors based on bucket value.");
		end
		imgui.TableNextColumn();
		imgui.Checkbox("##CDVSEn",clamit.settings.thresholds.v_s_enabled);
		imgui.SameLine();
		imgui.Text("Enabled.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Use these text colors based on session value.");
		end
		--
		imgui.EndTable();
	end
	--
	imgui.SeparatorText("Set Color Preset");
	--
	for i = 1, data.colorset_count do
		if (imgui.Button(data.colorset[i].name,{100,0})) then
			clamit.settings.display.colorset = table_copy(data.colorset[i]);
		end
		if imgui.IsItemHovered() then
			imgui.BeginTooltip();
			imgui.Text("Click to set the colors to the " .. data.colorset[i].name .. " preset.");
			imgui.EndTooltip();
		end
		imgui.SameLine();
		imgui.ColorButton("##CPDef_"..i, data.colorset[i].default);
		imgui.SameLine();
		imgui.ColorButton("##CPDis_"..i, data.colorset[i].disabled);
		imgui.SameLine();
		imgui.ColorButton("##CPBro_"..i, data.colorset[i].broken);
		imgui.SameLine();
		imgui.ColorButton("##CPDig_"..i, data.colorset[i].dig);
		imgui.SameLine();
		imgui.Text("/");
		imgui.SameLine();
		imgui.ColorButton("##CPWvlow_"..i, data.colorset[i].w_vlow);
		imgui.SameLine();
		imgui.ColorButton("##CPWlow_"..i, data.colorset[i].w_low);
		imgui.SameLine();
		imgui.ColorButton("##CPWmid_"..i, data.colorset[i].w_mid);
		imgui.SameLine();
		imgui.ColorButton("##CPWhigh_"..i, data.colorset[i].w_high);
		imgui.SameLine();
		imgui.ColorButton("##CPWfull_"..i, data.colorset[i].w_full);
		imgui.SameLine();
		imgui.Text("/");
		imgui.SameLine();
		imgui.ColorButton("##CPVneg_"..i, data.colorset[i].v_neg);
		imgui.SameLine();
		imgui.ColorButton("##CPVvlow_"..i, data.colorset[i].v_vlow);
		imgui.SameLine();
		imgui.ColorButton("##COVlow_"..i, data.colorset[i].v_low);
		imgui.SameLine();
		imgui.ColorButton("##CPVmid_"..i, data.colorset[i].v_mid);
		imgui.SameLine();
		imgui.ColorButton("##CPVhigh_"..i, data.colorset[i].v_high);
		imgui.SameLine();
		imgui.ShowHelp(data.colorset_desc[i]);
	end
	--
	imgui.Text("You can drag and drop these color squares onto the ones above to quickly copy");
	imgui.Text("individual colors!");
	imgui.Text();
	--
	if (check_horizon()) then
		imgui.SeparatorText("Are you colorblind?");
		imgui.Text("If you are colorblind, are these colors bad for you?")
		imgui.Text("If you get the colors set in a good way for you I can take them and add them as");
		imgui.Text("a preset for your type of colorblindness.")
		imgui.Text("Let me know if you see me online (Dieselpower) and have a color setup for me.")
		imgui.Text("(Please don't look at Window Type 7 & 8 and assume you're colorblind.");
		imgui.Text("They just looks that bad!)");
		imgui.Text("(But also, if you make a color set that works for them...)");
		imgui.Text("* This message should only show on HorizonXI, since that's where you'll see me.")
		imgui.Text();
	end
end
function render_config_sounders()
	imgui.SeparatorText("Sounders");
	imgui.Text();
	--
	imgui.SeparatorText("Dig Ready");
	--
	imgui.Checkbox("##SCDig",clamit.settings.sounders.dig_ready.enabled);
	imgui.SameLine();
	imgui.Text("Enabled.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("Play the sounder when the dig timer is done.");
	end
	--
	imgui.Checkbox("##SCDigRandom",clamit.settings.sounders.dig_ready.randomize);
	imgui.SameLine();
	imgui.Text("Randomize.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("Choose a random sound from the list every time.");
	end
	--
	imgui.SetNextItemWidth(250.0)
	if (imgui.BeginCombo("##CSDigReady",data.sounders.dig_ready.sound_list[clamit.settings.sounders.dig_ready.sound_selected[1]].label)) then
		for i = 1, data.sounders.dig_ready.sound_list_count do
			local is_selected = i == clamit.settings.sounders.dig_ready.sound_selected[1];
			if (imgui.Selectable(data.sounders.dig_ready.sound_list[i].label , is_selected)) then
				clamit.settings.sounders.dig_ready.sound_selected[1] = i;
			end
			if (is_selected) then imgui.SetItemDefaultFocus(); end
		end
		imgui.EndCombo();
	end
	imgui.SameLine();
	imgui.SetNextItemWidth(100.0)
	if (imgui.BeginCombo("##CSDigReadyVol",data.sounders_volume[clamit.settings.sounders.dig_ready.sound_volume])) then
		for i = 1, 3 do
			local is_selected = i == clamit.settings.sounders.dig_ready.sound_volume;
			if (imgui.Selectable(data.sounders_volume[i] , is_selected)) then
				clamit.settings.sounders.dig_ready.sound_volume = i;
			end
			if (is_selected) then imgui.SetItemDefaultFocus(); end
		end
		imgui.EndCombo();
	end
	imgui.SameLine();
	if (imgui.ArrowButton("##CSDigReadyTest", ImGuiDir_Right)) then
		play_dig_ready();
	end
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("Play the sounder.");
	end
	--
	imgui.Text();
	imgui.SeparatorText("Bucket Full");
	--
	imgui.Checkbox("##SCFull",clamit.settings.sounders.bucket_full.enabled);
	imgui.SameLine();
	imgui.Text("Enabled.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("Play the sounder when the bucket is full / ready to turn in.");
	end
	--
	imgui.Checkbox("##SCFullRandom",clamit.settings.sounders.bucket_full.randomize);
	imgui.SameLine();
	imgui.Text("Randomize.");
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("Choose a random sound from the list every time.");
	end
	--
	imgui.SetNextItemWidth(250.0)
	if (imgui.BeginCombo("##CSFullBucket",data.sounders.bucket_full.sound_list[clamit.settings.sounders.bucket_full.sound_selected[1]].label)) then
		for i = 1, data.sounders.bucket_full.sound_list_count do
			local is_selected = i == clamit.settings.sounders.bucket_full.sound_selected[1];
			if (imgui.Selectable(data.sounders.bucket_full.sound_list[i].label , is_selected)) then
				clamit.settings.sounders.bucket_full.sound_selected[1] = i;
			end
			if (is_selected) then imgui.SetItemDefaultFocus(); end
		end
		imgui.EndCombo();
	end
	imgui.SameLine();
	imgui.SetNextItemWidth(100.0)
	if (imgui.BeginCombo("##CSFullBucketVol",data.sounders_volume[clamit.settings.sounders.bucket_full.sound_volume])) then
		for i = 1, 3 do
			local is_selected = i == clamit.settings.sounders.bucket_full.sound_volume;
			if (imgui.Selectable(data.sounders_volume[i] , is_selected)) then
				clamit.settings.sounders.bucket_full.sound_volume = i;
			end
			if (is_selected) then imgui.SetItemDefaultFocus(); end
		end
		imgui.EndCombo();
	end
	imgui.SameLine();
	if (imgui.ArrowButton("##CSFullBucketTest", ImGuiDir_Right)) then
		play_bucket_full();
	end
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("Play the sounder.");
	end
	--
	imgui.Text();
	imgui.SeparatorText("Bucket Break");
	--
	imgui.Checkbox("##SCBreak",clamit.settings.sounders.bucket_break.enabled);
	imgui.SameLine();
	imgui.Text("Enabled.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Play the sounder when the bucket breaks.");
		end
	--
	imgui.Checkbox("##SCBreakRandom",clamit.settings.sounders.bucket_break.randomize);
	imgui.SameLine();
	imgui.Text("Randomize.");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Choose a random sound from the list every time.");
		end
	--
	imgui.SetNextItemWidth(250.0)
	if (imgui.BeginCombo("##CSBreakBucket",data.sounders.bucket_break.sound_list[clamit.settings.sounders.bucket_break.sound_selected[1]].label)) then
		for i = 1, data.sounders.bucket_break.sound_list_count do
			local is_selected = i == clamit.settings.sounders.bucket_break.sound_selected[1];
			if (imgui.Selectable(data.sounders.bucket_break.sound_list[i].label , is_selected)) then
				clamit.settings.sounders.bucket_break.sound_selected[1] = i;
			end
			if (is_selected) then imgui.SetItemDefaultFocus(); end
		end
		imgui.EndCombo();
	end
	imgui.SameLine();
	imgui.SetNextItemWidth(100.0)
	if (imgui.BeginCombo("##CSBreakBucketVol",data.sounders_volume[clamit.settings.sounders.bucket_break.sound_volume])) then
		for i = 1, 3 do
			local is_selected = i == clamit.settings.sounders.bucket_break.sound_volume;
			if (imgui.Selectable(data.sounders_volume[i] , is_selected)) then
				clamit.settings.sounders.bucket_break.sound_volume = i;
			end
			if (is_selected) then imgui.SetItemDefaultFocus(); end
		end
		imgui.EndCombo();
	end
	imgui.SameLine();
	if (imgui.ArrowButton("##CSBreakBucketTest", ImGuiDir_Right)) then
		play_bucket_break();
	end
	if (imgui.IsItemHovered()) then
		imgui.SetTooltip("Play the sounder.");
	end
	--
	if (clamit.settings.general.advanced[1] and clamit.settings.general.easter_eggs[1]) then
		imgui.Text();
		imgui.SeparatorText("???");
		--imgui.SameLine();
		if (imgui.ArrowButton("##CSWowTest", ImGuiDir_Right)) then
			clamit.settings.sounders.wow.enabled[1] = clamit.settings.sounders.bucket_full.enabled[1];
			clamit.settings.sounders.wow.sound_volume = clamit.settings.sounders.bucket_full.sound_volume;
			play_wow();
		end
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("???");
		end
		imgui.SameLine();
		if (imgui.ArrowButton("##CSHahaTest", ImGuiDir_Right)) then
			clamit.settings.sounders.haha.enabled[1] = clamit.settings.sounders.bucket_break.enabled[1];
			clamit.settings.sounders.haha.sound_volume = clamit.settings.sounders.bucket_break.sound_volume;
			play_haha();
		end
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("???");
		end
	end
end
function render_config_items()
	imgui.SeparatorText("Items");
	--
	local this_columns = 8;
	if (clamit.settings.general.server_horizonxi) then this_columns = this_columns + 1; end
	if (imgui.BeginTable("##ConfigItemsList", this_columns, bit.bor(ImGuiTableFlags_SizingFixedFit, ImGuiTableFlags_RowBg))) then
		imgui.TableSetupColumn('');
		imgui.TableSetupColumn('');
		imgui.TableSetupColumn('Item');
		imgui.TableSetupColumn('Pz');
		imgui.TableSetupColumn('Low');
		imgui.TableSetupColumn('High');
		imgui.TableSetupColumn('AH');
		imgui.TableSetupColumn('');
		if (clamit.settings.general.server_horizonxi) then
			imgui.TableSetupColumn('Skill');
		end
		imgui.TableHeadersRow();
		local icon_small_size = 16;
		for i = 1, data.items_count do
			local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
			local this_color = clamit.settings.display.colorset.default;
			if ((clamit.settings.general.server_disables_items[1] or clamit.settings.general.server_horizonxi) and clamit.settings.items_data[this_item].disabled[1]) then
				this_color = clamit.settings.display.colorset.disabled;
			end
			imgui.TableNextRow();
			imgui.TableNextColumn();
			if (clamit.settings.general.advanced[1] and (clamit.settings.general.server_disables_items[1] or clamit.settings.general.server_horizonxi)) then
				imgui.Checkbox("##EnableItem_" .. i,clamit.settings.items_data[this_item].disabled);
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Disable this item.\nThis is an advanced setting, be careful about changing it!");
				end
			else
				-- Should put some kind of active/inactive indicator here...
			end
			imgui.TableNextColumn();
			show_item_icon(this_item,icon_small_size,icon_small_size);
			imgui.TableNextColumn();
			imgui.TextColored(this_color,clamit.settings.items_data[this_item].name[clamit.settings.general.display_language[1]]);
			show_item_tooltip(this_item);
			imgui.TableNextColumn();
			if (clamit.settings.general.advanced[1]) then
				imgui.SetNextItemWidth(22.0)
				imgui.InputInt("##ItemWeight_" .. i,clamit.settings.items_data[this_item].weight,0);
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Item weight in pz.\nThis is an advanced setting, be careful about changing it!");
				end
				if (not clamit.settings.items_data[this_item].weight[1]) then
					clamit.settings.items_data[this_item].weight[1] = 0;
				elseif (clamit.settings.items_data[this_item].weight[1] < 0) then
					clamit.settings.items_data[this_item].weight[1] = 0;
				end
			else
				imgui.TextColored(this_color,clamit.settings.items_data[this_item].weight[1]);
			end
			imgui.TableNextColumn();
			if (clamit.settings.general.advanced[1]) then
				imgui.SetNextItemWidth(42.0)
				imgui.InputInt("##ItemVLow_" .. i,clamit.settings.items_data[this_item].vendor_low,0);
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("World Vendor value.\nThis is an advanced setting, be careful about changing it!");
				end
				if (not clamit.settings.items_data[this_item].vendor_low[1]) then
					clamit.settings.items_data[this_item].vendor_low[1] = 0;
				elseif (clamit.settings.items_data[this_item].vendor_low[1] < 0) then
					clamit.settings.items_data[this_item].vendor_low[1] = 0;
				end
			else
				imgui.TextColored(this_color,format_int(clamit.settings.items_data[this_item].vendor_low[1]) .. 'g');
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("World Vendor value.");
				end
			end
			imgui.TableNextColumn();
			if (clamit.settings.general.advanced[1]) then
				imgui.SetNextItemWidth(42.0)
				imgui.InputInt("##ItemVHigh_" .. i,clamit.settings.items_data[this_item].vendor_high,0);
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Town vendor value, with fame 4+.\nThis is an advanced setting, be careful about changing it!");
				end
				if (not clamit.settings.items_data[this_item].vendor_high[1]) then
					clamit.settings.items_data[this_item].vendor_high[1] = 0;
				elseif (clamit.settings.items_data[this_item].vendor_high[1] < 0) then
					clamit.settings.items_data[this_item].vendor_high[1] = 0;
				end
			else
				imgui.TextColored(this_color,format_int(clamit.settings.items_data[this_item].vendor_high[1]) .. 'g');
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Town vendor value, with fame 4+.");
				end
			end
			imgui.TableNextColumn();
			--imgui.Text(format_int(clamit.settings.item_list[this_item].ah_value[1]) .. 'g');
			if (not clamit.settings.items_data[this_item].disabled[1]) then
				imgui.SetNextItemWidth(42.0)
				imgui.InputInt("##ItemAHVal_" .. i,clamit.settings.items_data[this_item].ah_value,0);
				if (not clamit.settings.items_data[this_item].ah_value[1]) then
					clamit.settings.items_data[this_item].ah_value[1] = 0;
				elseif (clamit.settings.items_data[this_item].ah_value[1] < 0) then
					clamit.settings.items_data[this_item].ah_value[1] = 0;
				end
			else
				imgui.TextColored(this_color,format_int(clamit.settings.items_data[this_item].ah_value[1]) .. 'g');
			end
			if (imgui.IsItemHovered()) then
				imgui.SetTooltip("Value at the Auction House.\nThis can fluctuate a fair amount so you will need to update it sometimes.");
			end
			imgui.TableNextColumn();
			if (not clamit.settings.items_data[this_item].disabled[1]) then
				imgui.Checkbox("##ItemAH_" .. i,clamit.settings.items_data[this_item].use_ah);
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Use AH value for value calculations. Values of 0 default beck to vendor values.");
				end
			end
			if (clamit.settings.general.server_horizonxi) then
				imgui.TableNextColumn();
				if (clamit.settings.general.advanced[1]) then
					imgui.SetNextItemWidth(28.0)
					imgui.InputInt("##ItemCSL_" .. i,clamit.settings.items_data[this_item].skill,0);
					if (imgui.IsItemHovered()) then
						imgui.SetTooltip("Skill needed before this item can be dug up.\nSet to 101 for 'Unknown'.\nThis is an advanced setting, be careful about changing it!");
					end
					if (not clamit.settings.items_data[this_item].skill[1]) then
						clamit.settings.items_data[this_item].skill[1] = 0;
					elseif (clamit.settings.items_data[this_item].skill[1] < 0) then
						clamit.settings.items_data[this_item].skill[1] = 0;
					elseif (clamit.settings.items_data[this_item].skill[1] > 101) then
						clamit.settings.items_data[this_item].skill[1] = 101;
					end
				else
					if (clamit.settings.items_data[this_item].skill[1] > 100) then
						imgui.Text("UNKNOWN");
						if (imgui.IsItemHovered()) then
							imgui.SetTooltip("Skill required for this item is currently unknown, but higher than 20.");
						end
					elseif (clamit.settings.items_data[this_item].skill[1] == 0) then
						imgui.Text("ANY");
						if (imgui.IsItemHovered()) then
							imgui.SetTooltip("Can by dug up at any skill level.");
						end
					else
						imgui.Text(tostring(clamit.settings.items_data[this_item].skill[1]));
						if (imgui.IsItemHovered()) then
							imgui.SetTooltip("Lv"..tostring(clamit.settings.items_data[this_item].skill[1]).." clamming skill required.");
						end
					end
				end
			end
		end
		imgui.EndTable();
	end
end
function history_gained_value()
	local this_value = 0;
	for i = 1, data.items_count do
		local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
		this_value = this_value + (item_value(this_item) * clamit.statistics.items_data[this_item].gained);
	end
	return this_value;
end
function history_lost_value()
	local this_value = 0;
	for i = 1, data.items_count do
		local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
		this_value = this_value + (item_value(this_item) * clamit.statistics.items_data[this_item].lost);
	end
	return this_value;
end
function render_config_stats()
	imgui.SeparatorText("Statistics");
	imgui.SeparatorText("Revenue:")
	if (imgui.BeginTable("##ConfigStatsMainRev", 2, bit.bor(ImGuiTableFlags_SizingFixedFit))) then
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("            Total Gained:");
		imgui.TableNextColumn();
		imgui.TextColored(session_value_color(clamit.statistics.value_gained),format_int(clamit.statistics.value_gained) .. 'g');
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("          Total Adjusted:");
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Adjusted: recalculated based on current settings.");
		end
		imgui.TableNextColumn();
		this_gained_history = history_gained_value();
		imgui.TextColored(session_value_color(this_gained_history),format_int(this_gained_history) .. 'g');
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("              Total Lost:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.value_lost) .. 'g');
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("          Total Adjusted:");
		imgui.TableNextColumn();
		this_lost_history = history_lost_value();
		imgui.Text(format_int(this_lost_history) .. 'g');
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("      Total Buckets Cost:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.buckets_count * clamit.settings.general.server_bucket_price[1]) .. 'g');
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("     Broken Buckets Cost:");
		imgui.TableNextColumn();
		imgui.TextColored(clamit.settings.display.colorset.v_neg,format_int(clamit.statistics.buckets_broken * clamit.settings.general.server_bucket_price[1]) .. 'g');
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.TableNextColumn();
		--
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.TableNextColumn();
		--
		imgui.EndTable();
	end
	imgui.SeparatorText("Items Dug:")
	if (imgui.BeginTable("##ConfigStatsMainItems", 2, bit.bor(ImGuiTableFlags_SizingFixedFit))) then
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("              Total Seen:")
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.items_count));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("            Total Gained:")
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.items_gained_count));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("              Total Lost:")
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.items_lost_count));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("            Total Unique:")
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_count_unique);
		---
		imgui.EndTable();
	end
	imgui.SeparatorText("One Bucket Records:")
	if (imgui.BeginTable("##ConfigStatsMainRecords", 2, bit.bor(ImGuiTableFlags_SizingFixedFit))) then
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("         Most Items Seen:");
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_count_bucket);
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("       Most Items Gained:");
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_gained_count_bucket);
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("         Most Items Lost:");
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_lost_count_bucket);
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("         Most Items Lost:");
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_lost_count_bucket);
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("  Most Unique Items Seen:");
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_count_bucket_unique);
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("Most Unique Items Gained:");
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_gained_count_bucket_unique);
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("  Most Unique Items Lost:");
		imgui.TableNextColumn();
		imgui.Text(clamit.statistics.items_lost_count_bucket_unique);
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("    Highest Value Gained:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.value_gained_bucket) .. 'g');
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("      Highest Value Lost:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.value_lost_bucket) .. 'g');
		---
		imgui.EndTable();
	end
	imgui.SeparatorText("Buckets:")
	if (imgui.BeginTable("##ConfigStatsMainBuckets", 2, bit.bor(ImGuiTableFlags_SizingFixedFit))) then
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("           Total Buckets:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.buckets_count));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("            Total Breaks:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.buckets_broken));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("         Incident Breaks:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.buckets_incidents));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("          Total Upgrades:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.buckets_upgrades));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("           Total Turnins:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.buckets_turnins));
		---
		imgui.TableNextRow();
		imgui.TableNextColumn();
		imgui.Text("           Empty Turnins:");
		imgui.TableNextColumn();
		imgui.Text(format_int(clamit.statistics.buckets_empty));
		---
		imgui.EndTable();
	end
	if (clamit.statistics.just_one_more > 0 or clamit.statistics.just_one_oops > 0) then
		imgui.SeparatorText("???")
		if (imgui.BeginTable("##ConfigStatsMainOops", 2, bit.bor(ImGuiTableFlags_SizingFixedFit))) then
			if (clamit.statistics.just_one_more > 0) then
				imgui.TableNextRow();
				imgui.TableNextColumn();
				imgui.Text("          Just One More!:");
				imgui.TableNextColumn();
				imgui.Text(format_int(clamit.statistics.just_one_more));
			end
			---
			if (clamit.statistics.just_one_oops > 0) then
				imgui.TableNextRow();
				imgui.TableNextColumn();
				imgui.Text("          Just One Oops!:");
				imgui.TableNextColumn();
				imgui.Text(format_int(clamit.statistics.just_one_oops));
			end
			---
			imgui.EndTable();
		end
	end
end
function render_config_item_stats()
	local this_total_value = history_gained_value();
	imgui.SeparatorText("Item Statistics: " .. format_int(clamit.statistics.items_count) .. " items dug, " .. format_int(this_total_value) .. "g total value.");
	--
	if (imgui.BeginTable("##ConfigStatsItemsList", 13, bit.bor(ImGuiTableFlags_SizingFixedFit, ImGuiTableFlags_RowBg))) then
		imgui.TableSetupColumn('');
		imgui.TableSetupColumn('Item');
		imgui.TableSetupColumn('Drop');
		imgui.TableSetupColumn(' TS');
		imgui.TableSetupColumn(' TG');
		imgui.TableSetupColumn(' TL');
		imgui.TableSetupColumn(' HS');
		imgui.TableSetupColumn(' HG');
		imgui.TableSetupColumn(' HL');
		imgui.TableSetupColumn(' BB');
		imgui.TableSetupColumn(' TV');
		if (imgui.IsItemHovered()) then
			imgui.SetTooltip("Total value gained from this item.");
		end
		imgui.TableSetupColumn(' PV');
		imgui.TableSetupColumn('');
		imgui.TableHeadersRow();
		local icon_small_size = 16;
		for i = 1, data.items_count do
			local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
			local this_color = clamit.settings.display.colorset.default;
			if (not clamit.settings.items_data[this_item].disabled[1]) then
				imgui.TableNextRow();
				imgui.TableNextColumn();
				show_item_icon(this_item,icon_small_size,icon_small_size);
				imgui.TableNextColumn();
				imgui.TextColored(this_color,clamit.settings.items_data[this_item].name[clamit.settings.general.display_language[1]]);
				show_item_tooltip(this_item);
				imgui.TableNextColumn();
				-- Percentage calculation
				if (clamit.statistics.items_count > 0 and clamit.statistics.items_data[this_item].seen > 0) then
					local this_chance = (clamit.statistics.items_data[this_item].seen / clamit.statistics.items_count) * 100;
					imgui.TextColored(this_color,string.format("%.2f",this_chance) .. '%');
				else
					imgui.TextColored(clamit.settings.display.colorset.disabled,'N/A');
				end
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Drop chance based on your items dug.");
				end
				imgui.TableNextColumn();
				imgui.TextColored(this_color," "..format_int(clamit.statistics.items_data[this_item].seen));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Total times seen.");
				end
				imgui.TableNextColumn();
				imgui.TextColored(this_color," "..format_int(clamit.statistics.items_data[this_item].gained));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Total number gained.");
				end
				imgui.TableNextColumn();
				imgui.TextColored(this_color," "..format_int(clamit.statistics.items_data[this_item].lost));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Total number lost.");
				end
				imgui.TableNextColumn();
				imgui.TextColored(this_color," "..format_int(clamit.statistics.items_data[this_item].seen_bucket));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("The highest number seen in a single bucket.");
				end
				imgui.TableNextColumn();
				imgui.TextColored(this_color," "..format_int(clamit.statistics.items_data[this_item].gained_bucket));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("The highest number gained from a single bucket.");
				end
				imgui.TableNextColumn();
				imgui.TextColored(this_color," "..format_int(clamit.statistics.items_data[this_item].lost_bucket));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("The highest number lost in a single bucket.");
				end
				imgui.TableNextColumn();
				imgui.TextColored(this_color," "..format_int(clamit.statistics.items_data[this_item].breaks));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Number of times this broke a bucket.");
				end
				imgui.TableNextColumn();
				local this_value =item_value(this_item);
				this_value = this_value * clamit.statistics.items_data[this_item].gained;
				if (this_value > 0) then
					imgui.TextColored(item_value_color(this_value),format_int(this_value) .. 'g');
				else
					imgui.TextColored(clamit.settings.display.colorset.disabled,'N/A');
				end
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Total value gained from this item.\nDoes not account for bucket cost.");
				end
				imgui.TableNextColumn();
				if (clamit.statistics.items_count > 0 and clamit.statistics.items_data[this_item].gained > 0) then
					if (this_value > 0) then
						imgui.TextColored(this_color,string.format("%.2f",(this_value / this_total_value) * 100) .. "%");
					else
						imgui.TextColored(clamit.settings.display.colorset.disabled,'N/A');
					end
				else
					imgui.TextColored(clamit.settings.display.colorset.disabled,'N/A');
				end
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Percentage of total value from this item.\nDoes not account for bucket cost.");
				end
				imgui.TableNextColumn();
			end
		end
		imgui.EndTable();
	end
end
function render_commands()
	imgui.SeparatorText("Commands");
	imgui.Text();
	imgui.Text("/clamit  or  /clamit config");
	imgui.Text("Toggle open this config window.");
	imgui.Text();
	imgui.Text("/clamit help");
	imgui.Text("Print this list in the chat.");
	imgui.Text();
	imgui.Text("/clamit show");
	imgui.Text("Show the bucket window (unless it's disabled out of area).");
	imgui.Text();
	imgui.Text("/clamit show override");
	imgui.Text("Temporarily override the out of area setting.");
	imgui.Text();
	imgui.Text("/clamit hide");
	imgui.Text("End the timer for the bucket display.");
	imgui.Text("(Also ends the show override).");
	imgui.Text();
	imgui.Text("/clamit clear");
	imgui.Text("Clear the current session.");
	imgui.Text();
	imgui.Text("/clamit clear bucket");
	imgui.Text("Clear the contents of the bucket.");
	imgui.Text();
	imgui.Text("/clamit clear both");
	imgui.Text("Clear the current session and the contents of the bucket.");
	imgui.Text();
	if (clamit.settings.general.advanced[1]) then
		imgui.Text("/clamit add \"Item Name\"");
		imgui.Text("Add an item to the active bucket.");
		imgui.Text();
		imgui.Text("/clamit remove \"Item Name\"");
		imgui.Text("Remove an item from the active bucket.");
		imgui.Text();
		imgui.Text("/clamit search \"Item Name\"");
		imgui.Text("Search the potential drops list (Defaults to all).");
		imgui.Text();
	end
	imgui.Text("/clamit save");
	imgui.Text("Save the current settings / data.");
	imgui.Text();
	imgui.Text("/clamit load");
	imgui.Text("Load the settings / data, losing any changes not saved.");
	imgui.Text();
	imgui.Text("/clamit defaults");
	imgui.Text("Reset the settings back to default. Does not clear statistics data.");
end
function render_notes()
	imgui.SeparatorText("Notes");
	imgui.Text();
	imgui.Text("If the bucket details are incorrect, talking to the NPC can help fix them.");
	imgui.Text();
	imgui.Text("When you first talk to them it will detect if you have a bucket.");
	imgui.Text();
	imgui.Text("If you do have a bucket and you choose the default talk option,");
	imgui.Text("it will update the weight of your active bucket if there is a mismatch.");
	imgui.Text();
	imgui.Text("If there is a mismatch, it'll also make the best-guess for the bucket capacity.");
	imgui.Text("(It'll be accurate so long as it's not in the weight range of being 'full').");
	imgui.Text("(eg. 45-50 could be the initial bucket, or it could be the next bucket up).");
	if (clamit.settings.general.server_horizonxi) then
		imgui.Text("(HorizonXI's new update can muddy this a little too).");
	end
	imgui.Text();
	imgui.Text("It will also detect if you zone, and clear the bucket if it's active.");
	imgui.Text("Zoning loses the items, but the bucket maintains it's current weight & capacity.");
	imgui.Text("Zoning also loses any items waiting at the NPC from turning in without enough");
	imgui.Text("inventory space.");
	imgui.Text("You can add more into it when you return to the area, but the previous");
	imgui.Text("items are gone and are still taking up bucket capacity.");
	imgui.Text("(Logging or a game crash also count as zoning for this).");
	imgui.Text();
	imgui.Text("The biggest bucket always has a chance to break from an 'incident'.");
	imgui.Text("It's reported to be ~37% without HQ clamming top, and ~32% with.");
	if (clamit.settings.general.server_horizonxi) then
		imgui.Text("(Changed on HorizonXI with Level 10 clamming skill! See below).");
	end
	imgui.Text();
	imgui.Text("The statistics data is global, so it will add together everything from whichever");
	imgui.Text("characters you play with this installation.");
	imgui.Text();
	imgui.Text("You can mouse-over most item names to see a tooltip with some details Eg:");
	imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[1311].name[clamit.settings.general.display_language[1]]));
	show_item_tooltip(1311);
	imgui.Text("(All the items listed in the bucket will show this tooltip).");
	if (clamit.settings.general.server_horizonxi) then
		imgui.Text();
		imgui.Text();
		imgui.SeparatorText("Horizon Update");
		imgui.Text();
		imgui.Text("Most items can still drop from Lv0, but you will not see:");
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[887].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(887);
		imgui.SameLine();
		imgui.Text("   Now Level 10.");
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[1193].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(1193);
		imgui.SameLine();
		imgui.Text("  Now Level 20.");
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[690].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(690);
		imgui.SameLine();
		imgui.Text("          Currently Unknown.");
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[4328].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(4328);
		imgui.SameLine();
		imgui.Text("  Currently Unknown.");
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[4325].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(4325);
		imgui.SameLine();
		imgui.Text("    Currently Unknown.");
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[1446].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(1446);
		imgui.SameLine();
		imgui.Text(" Currently Unknown.");
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[703].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(703);
		imgui.SameLine();
		imgui.Text("    Currently Unknown.");
		imgui.Text("(Yes,");
		imgui.SameLine();
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[5124].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(5124);
		imgui.SameLine();
		imgui.Text("and");
		imgui.SameLine();
		imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[1311].name[clamit.settings.general.display_language[1]]));
		show_item_tooltip(1311);
		imgui.SameLine();
		imgui.Text("can drop at 0, they're just very random).");
		imgui.Text();
		imgui.Text("Level 10 Gives you Bucket Mastery I.");
		imgui.Text("Level 20 Gives you Bucket Mastery II.");
		imgui.Text();
		imgui.Text("Each level of Bucket Mastery increases you starting bucket capacity by 50.");
		imgui.Text("200 is still the maximum capacity.");
		imgui.Text();
		imgui.Text("The clamming 'incident' where something jumps into your bucket");
		imgui.Text("and breaks it, seems to be tied to the 3rd upgrade / 4th bucket.");
		imgui.Text("Meaning that with Level 10's first level of Bucket Mastery we no");
		imgui.Text("longer get a 3rd upgrade / 4th bucket, so no more incidents.");
		imgui.Text();
		imgui.Text("If you already have Level 10+ skill, you can push past the first capacty limit");
		imgui.Text("and the addon will automatically set your skill to Level 10.");
		imgui.Text("Again, if you are also Level 20+, you can push past the next limit and the addon");
		imgui.Text("will automatically set your skill to Level 20.");
		imgui.Text();
		imgui.Text("It will also read your skillup messages to set your exact level).");
		imgui.Text();
		imgui.Text("Your skill level will show in the top right of the bucket window.");
		imgui.Text();
		imgui.Text("Alternately, you can also set your skill level with this command:");
		imgui.Text("/clamit skill NUMBER");
		imgui.Text("(Where NUMBER is your skill level.");
		imgui.Text();
		imgui.Text("It doesn't need to be exact, just the major number part will do.");
		imgui.Text("(Eg, 10 if you're 10 or above, 20 if your 20 or above, etc).");
	end
	imgui.Text();
	imgui.Text();
	imgui.SeparatorText("Known Issues:");
	imgui.Text();
	imgui.Text("* Probably won't work well if you manage to connect to different servers");
	imgui.Text("  (excluding retail) with one Ashita install.");
	imgui.Text("  (Mainly due to some servers (HorizonXI) changing some details).");
	imgui.Text();
	imgui.Text("* It does not support dual-boxing, and I have no plans to make it do that.");
	imgui.Text("  (If you're dual boxing, you can probably do something much more profitable");
	imgui.Text("  than clamming, too...)");
	imgui.Text();
	imgui.Text();
end

function render_config()
	if (not clamit.settings.display.config_visible[1]) then return; end
	imgui.SetNextWindowSize({-1, -1}, ImGuiCond_Once);
	imgui.SetNextWindowSizeConstraints({ 710, 320 }, { 1024, 1024 });
	if (imgui.Begin('Clamit', clamit.settings.display.config_visible[1], ImGuiWindowFlags_NoFlags)) then
		if (imgui.BeginTable("##ConfigHeaderButtons", 1, bit.bor(ImGuiTableFlags_None))) then
			imgui.TableNextRow();
			imgui.TableNextColumn();
				if (imgui.Button('Clear Bucket')) then
					clear_bucket();
					add_message("Cleared Bucket.",false);
				end
				imgui.SameLine();
				if (imgui.Button('Clear Session')) then
					clear_session();
					add_message("Cleared Session.",false);
				end
				imgui.SameLine();
				if (imgui.Button('Clear Both')) then
					clear_bucket();
					clear_session();
					add_message("Cleared Bucket and Session.",false);
				end
				imgui.SameLine();
				if (imgui.Button('Save Settings')) then
					save_settings();
					save_statistics();
					save_userdata();
					add_message("Settings saved.");
				end
				imgui.SameLine();
				if (imgui.Button('Load Settings')) then
					load_settings();
					load_statistics();
					load_userdata();
					add_message("Settings loaded.");
				end
				imgui.SameLine();
				if (imgui.Button('Default Settings')) then
					reset_defaults();
					add_message("Settings reset to default, statistics data not cleared.",false);
				end
				imgui.SameLine();
				if (imgui.Button('Close')) then
					clamit.settings.display.config_visible[1] = false;
				end
			imgui.EndTable();
		end
		if (imgui.BeginTable("##ConfigMain", 2, bit.bor(ImGuiTableFlags_None))) then
			imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed, 100);
			imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthStretch, 100);
			imgui.TableNextRow();
			imgui.TableNextColumn();
			imgui.Text();
			-- Side menu
			if (imgui.Selectable("General", clamit.settings.display.config_tab == 1)) then
				clamit.settings.display.config_tab = 1;
			end
			if (imgui.Selectable("Display", clamit.settings.display.config_tab == 2)) then
				clamit.settings.display.config_tab = 2;
			end
			if (imgui.Selectable("Sounders", clamit.settings.display.config_tab == 3)) then
				clamit.settings.display.config_tab = 3;
			end
			imgui.Text();
			if (imgui.Selectable("Items", clamit.settings.display.config_tab == 4)) then
				clamit.settings.display.config_tab = 4;
			end
			imgui.Text();
			if (imgui.Selectable("Stats", clamit.settings.display.config_tab == 5)) then
				clamit.settings.display.config_tab = 5;
			end
			if (imgui.Selectable("Item Stats", clamit.settings.display.config_tab == 6)) then
				clamit.settings.display.config_tab = 6;
			end
			imgui.Text();
			if (imgui.Selectable("Commands", clamit.settings.display.config_tab == 7)) then
				clamit.settings.display.config_tab = 7;
			end
			imgui.Text();
			imgui.Text();
			if (imgui.Selectable("*Notes", clamit.settings.display.config_tab == 8)) then
				clamit.settings.display.config_tab = 8;
			end
			imgui.TableNextColumn();
			-- Actual config pages.
			if (clamit.settings.display.config_tab == 1) then
				render_config_general();
			elseif (clamit.settings.display.config_tab == 2) then
				render_config_display();
			elseif (clamit.settings.display.config_tab == 3) then
				render_config_sounders();
			elseif (clamit.settings.display.config_tab == 4) then
				render_config_items();
			elseif (clamit.settings.display.config_tab == 5) then
				render_config_stats();
			elseif (clamit.settings.display.config_tab == 6) then
				render_config_item_stats();
			elseif (clamit.settings.display.config_tab == 7) then
				render_commands();
			elseif (clamit.settings.display.config_tab == 8) then
				render_notes();
			end
			imgui.EndTable();
		end
	end
	imgui.End();
end

--[[%%RENDER_BUCKET%%--]]
function check_bucket_visibility()
	-- Check if the override is on...
	if (clamit.tracking.show_override) then clamit.settings.display.bucket.visible[1] = true; return true; end
	-- If the config window is showing, we show the bucket window as well.
	if (clamit.settings.display.config_visible[1]) then clamit.settings.display.bucket.visible[1] = true; return true; end
	-- If we don't show out of area, and we're not at Purgonorgo, we can do this.
	if (not clamit.settings.display.bucket.show_out_of_area[1] and not clamit.userstate.purgonorgo) then clamit.settings.display.bucket.visible[1] = false; return false; end
	-- If it's set to awlays show, and we're either in purgo or also set to show out of area, then we can do the east way again.
	if (clamit.settings.display.bucket.show_always[1] and (clamit.userstate.purgonorgo or clamit.settings.display.bucket.show_out_of_area[1])) then clamit.settings.display.bucket.visible[1] = true; return true; end
	-- Same as above, but for if we're not in the right place.
	if (clamit.settings.display.bucket.show_always[1] and not clamit.userstate.purgonorgo and not clamit.settings.display.bucket.show_out_of_area[1]) then clamit.settings.display.bucket.visible[1] = false; return false; end
	-- The rest relies on the timeout, thought we get one more easy freebie...
	if (clamit.tracking.last_action == 0 or clamit.tracking.last_action == nil) then clamit.settings.display.bucket.visible[1] = false; return false; end
	-- Now the regular timer check...
	local this_seconds = (ashita.time.clock()['ms'] - clamit.tracking.last_action) / 1000;
	if (this_seconds > 0 and this_seconds <= clamit.settings.display.bucket.timeout[1]) then
		clamit.settings.display.bucket.visible[1] = true;
		return truee;
	else
		clamit.settings.display.bucket.visible[1] = false;
		return false;
	end
end
function render_bucket()
	-- Run checks to see if we should be displaying the window
	check_bucket_visibility();
	if (not clamit.settings.display.bucket.visible[1]) then return; end -- Exit if it's not set to display.
	-- Setup a data structure - makes it so we don't get errors if it's displaying without a properly logged in character, and (theoretically) easier to change the layout...
	local bucket_info = T {
		-- Top section
		character = "Nobody";
		bucket_status = "[Unknown]",
		bucket_status_color = clamit.settings.display.colorset.disabled,
		bucket_weight = "??/??",
		bucket_weight_color = clamit.settings.display.colorset.disabled,
		dig_timer = "Ready!",
		dig_timer_color = clamit.settings.display.colorset.dig,
		break_chance = "N/A",
		break_chance_color = clamit.settings.display.colorset.disabled,
		break_chance_adjusted = false,
		break_chance_tooltip = false;
		bucket_value = "N/A",
		bucket_value_color = clamit.settings.display.colorset.disabled,
		-- Contents section
		bucket_contents_count = 0,
		bucket_contents = T {},
		--[[
			[i].key = data.alpha_sort[i],
			[i].name = clamit.settings.item_list[x].name,
			[i].name_color = clamit.settings.display.colorset.default,
			[i].count = 1,
			[i].count_color = clamit.settings.display.colorset.default,
			[i].value = "", -- format_int(count * value)+"g".
			[i].value_color = clamit.settings.display.colorset.default, (Mainly for if the total value crosses the next threshold)
		--]]
		-- Session section. Don't need to worry about the gil icon, since it doesn't change.
		buckets_cost = "0g",
		lost_value = "0g",
		gil_per_hour = "0g",
		total_value = "0g", -- Will take settings.general.bucket.subtract_bucket_price into account.
		total_value_color = clamit.settings.display.colorset.default,
	};
	-- Scaling Stuff
	local icon_full_size = 44;
	local icon_small_size = 16;
	local this_font_size_header = 1.1;
	local this_font_size = 1;
	if (clamit.settings.display.bucket.scale[1] ~= 1) then
	--if (true) then
		local this_scale = clamit.settings.display.bucket.scale[1];
		--local this_scale = 1.5;
		if (this_scale < 0.5) then this_scale = 0.5; end
		if (this_scale > 1.5) then this_scale = 2; end
		icon_full_size = math.floor((icon_full_size * this_scale) + 0.5);
		icon_small_size = math.floor((icon_small_size * this_scale) + 0.5);
		this_font_size_header = this_font_size_header * this_scale;
		this_font_size = this_font_size * this_scale;
	end
	-- Pre-calculate some things
	local this_gender = clamit.userstate.race_id % 2;
	if (clamit.userstate.logged_in) then
		-- Since a character is logged in, we can populate the data structure...
		bucket_info.character = clamit.userstate.character;
		local weight_diff = clamit.userdata.bucket.capacity - clamit.userdata.bucket.weight;
		-- Bucket Status
		if (clamit.userdata.bucket.active and clamit.userdata.bucket.broken) then
			bucket_info.bucket_status = '[Broken]';
			bucket_info.bucket_status_color = clamit.settings.display.colorset.broken;
		elseif (not clamit.userdata.bucket.active) then
			bucket_info.bucket_status = '[No Bucket]';
			bucket_info.bucket_status_color = clamit.settings.display.colorset.disabled;
		elseif (clamit.userdata.bucket.active and clamit.userdata.bucket.zoned) then
			bucket_info.bucket_status = '[Zoned]';
			bucket_info.bucket_status_color = clamit.settings.display.colorset.default;
		else
			if (weight_diff >= 0 and weight_diff <= clamit.settings.thresholds.w_full[1]) then
				bucket_info.bucket_status = '[Full]';
				bucket_info.bucket_status_color = clamit.settings.display.colorset.w_full;
			else
				bucket_info.bucket_status = '[OK]';
				bucket_info.bucket_status_color = clamit.settings.display.colorset.default;
			end
		end
		-- Bucket Weight
		if (clamit.userdata.bucket.broken and clamit.userdata.bucket.active) then
			bucket_info.bucket_weight = '--/--';
			bucket_info.bucket_weight_color = clamit.settings.display.colorset.broken;
		elseif (not clamit.userdata.bucket.active) then
			bucket_info.bucket_weight = 'N/A';
			bucket_info.bucket_weight_color = clamit.settings.display.colorset.disabled;
		else
			bucket_info.bucket_weight = clamit.userdata.bucket.weight .. '/' .. clamit.userdata.bucket.capacity;
			bucket_info.bucket_weight_color = weight_color(weight_diff);
		end
		-- Dig Timer is simple enough to not pre-calculate
		if (clamit.settings.dig_timer.counter == 0) then
			bucket_info.dig_timer = "Ready!";
		else
			bucket_info.dig_timer = tostring(clamit.settings.dig_timer.counter);
		end
		-- Break Chance
		if (clamit.userdata.bucket.active and not clamit.userdata.bucket.broken) then
			local this_break_chance, this_break_adjusted = break_chance();
			bucket_info.break_chance = string.format("%.2f",tonumber(this_break_chance)) .. '%';
			bucket_info.break_chance_adjusted = this_break_adjusted;
			bucket_info.break_chance_tooltip = get_break_chance_tooltip(this_break_chance, this_break_adjusted);
			bucket_info.break_chance_color = clamit.settings.display.colorset.default;
			if (this_break_chance > 100) then -- These numbers are a little arbitrary, but I've tried to align them with approximate drop chances of certain things... No idea for Igneous Rock chance tho.
				-- If it got here, it's already broken, or there's something wrong.
				bucket_info.break_chance_color = clamit.settings.display.colorset.w_broken;
			elseif (this_break_chance <= 100 and this_break_chance >= 50) then
				bucket_info.break_chance_color = clamit.settings.display.colorset.w_high;
			elseif (this_break_chance < 50 and this_break_chance >= 30) then
				-- Tropical Clam + Jacknife + Pebble + White Sand should fall within this range.
				bucket_info.break_chance_color = clamit.settings.display.colorset.w_mid;
			elseif (this_break_chance < 30 and this_break_chance >= 10) then
				-- Tropical Clam + Jacknife should fall within this range.
				bucket_info.break_chance_color = clamit.settings.display.colorset.w_low;
			elseif (this_break_chance < 10 and this_break_chance >= 1) then
				-- Tropical Clam should fall within this range.
				bucket_info.break_chance_color = clamit.settings.display.colorset.w_vlow;
			else
				bucket_info.break_chance_color = clamit.settings.display.colorset.default;
			end
		end
		-- Bucket Value/Profit
		if (clamit.userdata.bucket.active and not clamit.userdata.bucket.broken) then
			local this_bucket_value = contents_value(clamit.userdata.bucket.contents);
			if (clamit.settings.display.bucket.subtract_bucket_price[1]) then
				this_bucket_value = this_bucket_value - clamit.settings.general.server_bucket_price[1];
			end
			bucket_info.bucket_value = format_int(this_bucket_value, clamit.settings.general.display_language[1]) .. 'g';
			bucket_info.bucket_value_color = bucket_value_color(this_bucket_value);
		end
		-- Bucket Contents
		for i = 1, data.items_count do
			local this_item = data.items_sort[clamit.settings.general.display_language[1]][i];
			if (clamit.userdata.bucket.contents[this_item] ~= nil) then
				local this_value = item_value(this_item);
				bucket_info.bucket_contents_count = bucket_info.bucket_contents_count + 1;
				bucket_info.bucket_contents[bucket_info.bucket_contents_count] = T {};
				bucket_info.bucket_contents[bucket_info.bucket_contents_count].key = this_item;
				bucket_info.bucket_contents[bucket_info.bucket_contents_count].name = clamit.settings.items_data[this_item].name[clamit.settings.general.display_language[1]];
				bucket_info.bucket_contents[bucket_info.bucket_contents_count].name_color = item_value_color(this_value);
				bucket_info.bucket_contents[bucket_info.bucket_contents_count].count = pad_to(clamit.userdata.bucket.contents[this_item],2,true) .. 'x';
				bucket_info.bucket_contents[bucket_info.bucket_contents_count].count_color = clamit.settings.display.colorset.default;
				bucket_info.bucket_contents[bucket_info.bucket_contents_count].value = '(' .. format_int(this_value * clamit.userdata.bucket.contents[this_item],clamit.settings.general.display_language[1]) .. 'g)';
				this_value = this_value * clamit.userdata.bucket.contents[this_item];
				bucket_info.bucket_contents[bucket_info.bucket_contents_count].value_color = item_value_color(this_value);
			end
		end
		-- Session Parts
		if (clamit.userdata.session.start_time ~= 0) then -- no point doing this if there's no session...
			local this_buckets_cost = clamit.userdata.session.buckets_count * clamit.settings.general.server_bucket_price[1];
			bucket_info.buckets_cost = format_int(this_buckets_cost, clamit.settings.general.display_language[1]) .. "g";
			bucket_info.lost_value = format_int(contents_value(clamit.userdata.session.lost), clamit.settings.general.display_language[1]) .. "g";
			bucket_info.gil_per_hour = format_int(clamit.tracking.gil_per_hour, clamit.settings.general.display_language[1]) .. "g";
			local this_value = contents_value(clamit.userdata.session.gained);
			if (clamit.settings.display.bucket.subtract_bucket_price[1] and clamit.userdata.session.buckets_count > 0) then
				this_value = this_value - this_buckets_cost;
			end
			bucket_info.total_value = format_int(this_value, clamit.settings.general.display_language[1]) .. 'g';
			bucket_info.total_value_color = session_value_color(this_value);
		end
	end
	if (not clamit.userstate.logged_in) then
		-- Put in a default item as an example...
		bucket_info.bucket_contents_count = 1;
		bucket_info.bucket_contents[1] = T {
			key = 1311,
			name = data.items_data[1311].name[clamit.settings.general.display_language[1]];
			name_color = clamit.settings.display.colorset.default;
			count = " 1x";
			count_color = clamit.settings.display.colorset.default;
			value = '(' .. format_int(data.items_data[1311].vendor_low[1], clamit.settings.general.display_language[1]) .. 'g)';
			value_color = clamit.settings.display.colorset.v_high;
		};
	end
	-- Setup for the window
	imgui.SetNextWindowSize({-1, -1}, ImGuiCond_Always);
	imgui.SetNextWindowSizeConstraints({ 64, 64 }, { 1024, 1024 });
	local this_window_nobg = 0;
	local this_set_border_style = false;
	if (clamit.settings.display.bucket.fancy_bg_enabled[1] and not clamit.window_bg_load_failed) then
		this_window_nobg = ImGuiWindowFlags_NoBackground;
		-- Because windows have a default 1px border, which we don't want:
		imgui.PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0);
		this_set_border_style = true; -- So we know to do a PopStyleVar(1) at the end
	end
	imgui.PushStyleColor(ImGuiCol_Text, clamit.settings.display.colorset.default);
	-- Begin the actual rendering and layout
	if (imgui.Begin('Clamit##Bucket', clamit.settings.display.bucket.visible[1], bit.bor(ImGuiWindowFlags_NoDecoration, ImGuiWindowFlags_AlwaysAutoResize, ImGuiWindowFlags_NoFocusOnAppearing, ImGuiWindowFlags_NoNav, this_window_nobg))) then
		-- Draw the fancy background if we need to
		if (clamit.settings.display.bucket.fancy_bg_enabled[1] and not clamit.window_bg_load_failed) then draw_fancy_background(); end
		-- Draw the contents, in 3 sections.
		if (imgui.BeginTable("##BucketMain", 1, bit.bor(ImGuiTableFlags_None), 0.0, 0.0)) then
			-- The Header section
			imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthStretch, 1.0);
			imgui.TableNextRow();
			imgui.TableNextColumn();
			imgui.PushStyleColor(ImGuiCol_Text, {0.7, 1.0, 1.0, 1.0}); -- Party Member blue.
			local this_clamming_skill = "";
			if (clamit.userdata.tracking.clamming_skill > 0) then this_clamming_skill = " [" .. tostring(clamit.userdata.tracking.clamming_skill) .. "]"; end
			imgui.SeparatorText(tostring(bucket_info.character) .. "'s Bucket" .. this_clamming_skill);
			imgui.PopStyleColor(1);
			if (imgui.BeginTable("##BucketHeader", 2, bit.bor(ImGuiTableFlags_None))) then
				imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed, icon_full_size);
				imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthStretch, 1.0);
				imgui.TableNextRow();
				imgui.TableNextColumn();
				if (imgui.BeginTable("##BucketHeaderIcons", 1, bit.bor(ImGuiTableFlags_None), 0.0, 0.0)) then
					imgui.TableNextRow();
					imgui.TableNextColumn();
					show_body_icon(icon_full_size,icon_full_size);
					imgui.TableNextRow();
					imgui.TableNextColumn();
					show_legs_icon(icon_full_size,icon_full_size);
					imgui.EndTable();
				end
				imgui.TableNextColumn();
				if (imgui.BeginTable("##BucketHeaderStatus", 2, bit.bor(ImGuiTableFlags_SizingFixedFit), 0.0, 0.0)) then
					imgui.TableNextRow();
					imgui.TableNextColumn();
					imgui.Text('Bucket Status:');
					imgui.TableNextColumn();
					imgui.TextColored(bucket_info.bucket_status_color,bucket_info.bucket_status);
					imgui.TableNextRow();
					imgui.TableNextColumn();
					imgui.Text('Bucket Weight:');
					imgui.TableNextColumn();
					imgui.TextColored(bucket_info.bucket_weight_color,bucket_info.bucket_weight);
					imgui.TableNextRow();
					imgui.TableNextColumn();
					imgui.Text('    Dig Timer:');
					imgui.TableNextColumn();
					imgui.TextColored(bucket_info.dig_timer_color,bucket_info.dig_timer);
					imgui.TableNextRow();
					imgui.TableNextColumn();
					imgui.Text(' Break Chance:');
					imgui.TableNextColumn();
					imgui.TextColored(bucket_info.break_chance_color,bucket_info.break_chance);
					if (imgui.IsItemHovered()) then
						imgui.SetTooltip(bucket_info.break_chance_tooltip);
					end
					imgui.TableNextRow();
					imgui.TableNextColumn();
					if (clamit.settings.display.bucket.subtract_bucket_price[1]) then
						imgui.Text("Bucket Profit:");
					else
						imgui.Text(" Bucket Value:");
					end
					imgui.TableNextColumn();
					imgui.TextColored(bucket_info.bucket_value_color,bucket_info.bucket_value);
					imgui.EndTable();
				end
				imgui.EndTable();
			end
			-- The Contents section
			if (clamit.userdata.bucket.active) then
				imgui.TableNextRow();
				imgui.TableNextColumn();
				imgui.SeparatorText("Bucket Contents");
				if (clamit.userdata.bucket.zoned) then
					imgui.Text("  You zoned with an active bucket!");
					if (clamit.userdata.bucket.weight > contents_weight(clamit.userdata.bucket.contents)) then imgui.Text("  Some items were flushed away."); end
				end
				if (bucket_info.bucket_contents_count > 0) then
					imgui.PushStyleVar(ImGuiStyleVar_CellPadding, {2.0, 1.0});
					if (imgui.BeginTable("##BucketContents", 3, bit.bor(ImGuiTableFlags_SizingFixedFit), 0.0, 0.0)) then
						for i = 1, bucket_info.bucket_contents_count do
							if (bucket_info.bucket_contents[i] ~= nil and bucket_info.bucket_contents[i] ~= {}) then
								imgui.TableNextRow();
								imgui.TableNextColumn();
								imgui.TextColored(bucket_info.bucket_contents[i].count_color,bucket_info.bucket_contents[i].count);
								imgui.TableNextColumn();
								--if (clamit.item_icons[bucket_info.bucket_contents[i].key].Pointer ~= nil) then imgui.Image(clamit.item_icons[bucket_info.bucket_contents[i].key].Pointer, { 16, 16 }); end
								show_item_icon(bucket_info.bucket_contents[i].key,icon_small_size,icon_small_size);
								imgui.TableNextColumn();
								imgui.TextColored(bucket_info.bucket_contents[i].name_color,bucket_info.bucket_contents[i].name);
								show_item_tooltip(bucket_info.bucket_contents[i].key,true);
								imgui.SameLine();
								imgui.TextColored(bucket_info.bucket_contents[i].value_color,bucket_info.bucket_contents[i].value);
							end
						end
						imgui.EndTable();
					end
					imgui.PopStyleVar(1);
				end
				if (clamit.userdata.bucket.broken) then
					if (clamit.userdata.bucket.break_incident) then
						imgui.Text("  Something jumped into\n  your bucket and broke it!");
					elseif (clamit.userdata.bucket.break_item ~= 0) then
						imgui.Text("  A");
						imgui.SameLine();
						imgui.TextColored({0.6,1.0,0.2,1.0},tostring(clamit.settings.items_data[clamit.userdata.bucket.break_item].name[clamit.settings.general.display_language[1]]));
						show_item_tooltip(clamit.userdata.bucket.break_item);
						imgui.SameLine();
						imgui.Text("broke your bucket!");
						imgui.Text("  It was worth");
						imgui.SameLine();
						imgui.TextColored(bucket_value_color(clamit.userdata.bucket.break_value),format_int(clamit.userdata.bucket.break_value).."g");
						if (imgui.IsItemHovered()) then
							imgui.SetTooltip("(Does not account for bucket cost).");
						end
						imgui.SameLine(0,0);
						imgui.Text("!");
					end
				end
				imgui.Text("   Item Count:");
				imgui.SameLine();
				imgui.Text(format_int(clamit.userdata.bucket.items_count,clamit.settings.general.display_language[1]));
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Total number of items.");
				end
				imgui.SameLine();
				imgui.Text('(' .. format_int(clamit.userdata.bucket.items_count_unique,clamit.settings.general.display_language[1]) .. ')');
				if (imgui.IsItemHovered()) then
					imgui.SetTooltip("Number of unique items.");
				end
			end
			-- The Session / Summary section
			if (clamit.userdata.session.start_time ~= 0) then
				imgui.TableNextRow();
				imgui.TableNextColumn();
				imgui.SeparatorText('Session - ' .. session_timer());
				if (clamit.userdata.tracking.last_session_time > 0) then
					imgui.Text("   Previous: " .. session_timer(clamit.userdata.tracking.last_session_time,true));
					local this_last_session_value = clamit.userdata.tracking.last_session_value;
					if (clamit.settings.display.bucket.subtract_bucket_price[1]) then
						this_last_session_value = this_last_session_value - (clamit.settings.general.server_bucket_price[1] * clamit.userdata.tracking.last_session_buckets);
						imgui.Text("     Profit:");
					else
						imgui.Text("      Value:");
					end
					imgui.SameLine();
					imgui.TextColored(session_value_color(this_last_session_value),format_int(this_last_session_value,clamit.settings.general.display_language[1])..'g');
					imgui.Separator();
				else
					--imgui.SeparatorText('Session - ' .. session_timer());
				end
				if (clamit.settings.display.bucket.session_extras[1]) then
					if (imgui.BeginTable("##BucketSessionExtras", 5, bit.bor(ImGuiTableFlags_SizingFixedFit), 0.0, 0.0)) then
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text('   Items:');
						imgui.TableNextColumn();
						imgui.TableNextColumn();
						imgui.Text(' ');
						imgui.TableNextColumn();
						imgui.Text(' Buckets:');
						imgui.TableNextColumn();
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text('     Dug:');
						imgui.TableNextColumn();
						imgui.Text(tostring(clamit.userdata.session.items_count));
						imgui.TableNextColumn();
						imgui.TableNextColumn();
						imgui.Text('   Total:');
						imgui.TableNextColumn();
						imgui.Text(tostring(clamit.userdata.session.buckets_count));
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text('    Lost:');
						imgui.TableNextColumn();
						imgui.Text(tostring(clamit.userdata.session.items_lost));
						imgui.TableNextColumn();
						imgui.TableNextColumn();
						imgui.Text('  Breaks:');
						imgui.TableNextColumn();
						imgui.Text(tostring(clamit.userdata.session.buckets_breaks));
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text('  Gained:');
						imgui.TableNextColumn();
						imgui.Text(tostring(clamit.userdata.session.items_gained));
						imgui.TableNextColumn();
						imgui.TableNextColumn();
						imgui.Text('Upgrades:');
						imgui.TableNextColumn();
						imgui.Text(tostring(clamit.userdata.session.buckets_upgrades));
						imgui.EndTable();
					end
				end
				if (imgui.BeginTable("##BucketSessionValueContainer", 2, bit.bor(ImGuiTableFlags_None))) then
					imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthFixed, icon_full_size);
					imgui.TableSetupColumn('', ImGuiTableColumnFlags_WidthStretch, 1.0);
					imgui.TableNextRow();
					imgui.TableNextColumn();
					imgui.PushStyleVar(ImGuiStyleVar_CellPadding, {2.0, 0.0});
					if (imgui.BeginTable("##BucketSessionIcon", 1, bit.bor(ImGuiTableFlags_SizingFixedFit), 0.0, 0.0)) then
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text();
						imgui.TableNextRow();
						imgui.TableNextColumn();
						show_gil_icon(icon_full_size, icon_full_size);
						imgui.EndTable();
					end
					imgui.PopStyleVar(1);
					imgui.TableNextColumn();
					if (imgui.BeginTable("##BucketSessionValues", 2, bit.bor(ImGuiTableFlags_SizingFixedFit), 0.0, 0.0)) then
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text("Buckets Cost:");
						imgui.TableNextColumn();
						imgui.Text(bucket_info.buckets_cost);
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text('  Lost Value:');
						imgui.TableNextColumn();
						imgui.Text(bucket_info.lost_value);
						imgui.TableNextRow();
						imgui.TableNextColumn();
						imgui.Text('Gil Per Hour:');
						imgui.TableNextColumn();
						imgui.Text(bucket_info.gil_per_hour);
						imgui.TableNextRow();
						imgui.TableNextColumn();
						if (clamit.settings.display.bucket.subtract_bucket_price[1]) then
							imgui.Text('Total Profit:');
						else
							imgui.Text(' Total Value:');
						end
						imgui.TableNextColumn();
						imgui.TextColored(bucket_info.total_value_color,bucket_info.total_value);
						imgui.EndTable();
					end
					imgui.EndTable();
				end
			end
			if (clamit.tracking.items_waiting) then
				if (imgui.BeginTable("##BucketItemsWaiting", 1, bit.bor(ImGuiTableFlags_SizingFixedFit), 0.0, 0.0)) then
					imgui.TableNextRow();
					imgui.TableNextColumn();
					imgui.SeparatorText("Full Inventory");
					imgui.TableNextRow();
					imgui.TableNextColumn();
					imgui.Text('Items waiting at the NPC!');
					imgui.SameLine();
					imgui.ShowHelp("You turned in a bucket with insufficient inventory space available.");
					imgui.EndTable();
				end
			end
			imgui.EndTable();
		end
	end
	imgui.End();
	imgui.PopStyleColor(1); -- Pop-out the default font color.
	-- Pop-out the border style if we set it.
	if (this_set_border_style) then imgui.PopStyleVar(1); end
end


--[[%%D3D_PRESENT%%--]]
ashita.events.register('d3d_present', 'd3d_present_callback1', function ()
	local start_time = ashita.time.clock()['ms'];
	-- Update userstate if necessary (Can't completely rely on packets, as there's some delay loading info we need)
	process_zone();
	-- Clear contents of the bucket if we've left Bibiki Bay (process_zone() will flag it if we go from purgonorgo to somewhere else)
	zone_bucket();
	-- Print any pending messages
	print_messages();
	-- Check / update the dig timer
	process_dig_timer();
	-- Update gil_per_hour if we need to
	process_gph();
	-- Show the config window - do this one first, since we will be forcing the bucket window to show when the config window is open.
	render_config();
	-- Show the bucket window
	render_bucket();
end);
