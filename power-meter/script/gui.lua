local function get_pole_unit_number_for(entity)
	if entity.name == "power-meter" then
		return entity.unit_number
	elseif entity.name == "power-meter-output" then
		return storage.power_meter_outputs[entity.unit_number]
	end
	return nil
end

local function format_mw(value)
	if value == nil then return "—" end
	return string.format("%d MW", value)
end

local function build_gui(player, pole, data)
	local gui_name = "power_meter_gui_" .. pole.unit_number
	if player.gui.screen[gui_name] then
		return
	end

	local frame = player.gui.screen.add({
		type = "frame",
		name = gui_name,
		direction = "vertical",
	})
	frame.auto_center = true

	local titlebar = frame.add({ type = "flow" })
	titlebar.drag_target = frame
	titlebar.add({
		type = "label",
		style = "frame_title",
		caption = "Power Meter",
		ignored_by_interaction = true,
	})
	local filler = titlebar.add({
		type = "empty-widget",
		style = "draggable_space",
		ignored_by_interaction = true,
	})
	filler.style.height = 24
	filler.style.horizontally_stretchable = true
	titlebar.add({
		type = "sprite-button",
		name = "power-meter-close-button",
		style = "frame_action_button",
		sprite = "utility/close",
		hovered_sprite = "utility/close_black",
		clicked_sprite = "utility/close_black",
		tooltip = { "gui.close-instruction" },
	})

	local content = frame.add({
		type = "frame",
		name = "content",
		direction = "vertical",
		style = "entity_frame",
	})
	content.style.horizontally_stretchable = true

	-- Copper wire / electric network status
	local power_connected = pole.electric_network_id ~= nil
	local power_status = content.add({
		type = "frame",
		name = "power_status",
		direction = "horizontal",
		style = "subheader_frame",
	})
	power_status.style.horizontally_stretchable = true
	power_status.style.horizontally_squashable = true
	power_status.style.top_margin = -8
	power_status.style.left_margin = -12
	power_status.style.right_margin = -12
	power_status.add({
		type = "label",
		name = "power_status_label",
		style = "subheader_label",
		caption = power_connected
			and "Wired to a power network"
			or "Not wired - connect copper wire to a power pole",
	})

	-- Live readings
	local readings = content.add({ type = "flow", name = "readings", direction = "vertical" })
	readings.style.top_margin = 4
	readings.style.bottom_margin = 4
	local prod_row = readings.add({ type = "flow", direction = "horizontal" })
	prod_row.add({ type = "label", caption = "Current production:" }).style.minimal_width = 160
	prod_row.add({
		type = "label",
		name = "current_production_value",
		caption = format_mw(data.last_production_mw),
	})
	local cap_row = readings.add({ type = "flow", direction = "horizontal" })
	cap_row.add({ type = "label", caption = "Maximum capacity:" }).style.minimal_width = 160
	local cap_caption = format_mw(data.last_capacity_mw)
	if data.capacity_scan then
		cap_caption = cap_caption .. "  (scan in progress, updating...)"
	end
	cap_row.add({
		type = "label",
		name = "max_production_value",
		caption = cap_caption,
	})

	content.add({ type = "line" })

	-- Circuit network status
	local red_network = nil
	local green_network = nil
	if data.output and data.output.valid then
		-- get_circuit_network()'s exact defines.wire_connector_id name for a
		-- constant combinator's single (broadcast-only) connector hasn't
		-- been confirmed - "circuit_red"/"circuit_green" turned out not to
		-- work even though the connection itself is live (P does reach the
		-- wire), so a couple of plausible candidates are tried defensively
		-- and the first one that returns a real network wins.
		local function try_network(candidates)
			for _, id_name in ipairs(candidates) do
				local id = defines.wire_connector_id[id_name]
				if id then
					local ok, network = pcall(function() return data.output.get_circuit_network(id) end)
					if ok and network then return network end
				end
			end
			return nil
		end
		red_network = try_network({ "circuit_red", "combinator_output_red", "combinator_input_red" })
		green_network = try_network({ "circuit_green", "combinator_output_green", "combinator_input_green" })
	end
	content.add({
		type = "label",
		name = "circuit_status_label",
		caption = (red_network or green_network)
			and "Connected to circuit network"
			or "Not connected to a circuit network",
	})

	content.add({ type = "line" })

	-- Signal pickers
	local p_row = content.add({ type = "flow", name = "p_row", direction = "horizontal" })
	p_row.style.vertical_align = "center"
	p_row.add({ type = "label", caption = "Current production signal:" }).style.minimal_width = 190
	p_row.add({
		type = "choose-elem-button",
		name = "power-meter-signal-p",
		style = "slot_button_in_shallow_frame",
		elem_type = "signal",
		signal = data.signal_p,
	})

	local m_row = content.add({ type = "flow", name = "m_row", direction = "horizontal" })
	m_row.style.vertical_align = "center"
	m_row.add({ type = "label", caption = "Maximum capacity signal:" }).style.minimal_width = 190
	m_row.add({
		type = "choose-elem-button",
		name = "power-meter-signal-m",
		style = "slot_button_in_shallow_frame",
		elem_type = "signal",
		signal = data.signal_m,
	})

	content.add({
		type = "label",
		caption = "Values are reported in megawatts (MW). Clear a picker to stop sending that signal.",
		style = "info_label",
	}).style.single_line = false

	-- Temporary diagnostics for the maximum-production scan, to help track
	-- down why it may be reading 0 on some networks. Safe to remove once
	-- that's confirmed working reliably.
	-- Uncomment the assignment below to re-enable debug output
	local dbg = nil --data.capacity_debug
	if dbg then
		content.add({ type = "line" })
		local dbg_text
		if not dbg.network_id then
			dbg_text = "Debug: pole has no electric_network_id"
		else
			dbg_text = string.format(
				"Debug: network_id=%s, %d sub-network(s) merged, %d producer(s) in scan radius, %d on this network, %d contributed, %d errored/skipped",
				tostring(dbg.network_id), dbg.sub_networks or 1, dbg.in_range, dbg.on_network, dbg.contributed, dbg.errored
			)
		end
		content.add({ type = "label", caption = dbg_text, style = "info_label" }).style.single_line = false
		if dbg.first_error then
			content.add({
				type = "label",
				caption = "First skipped entity: " .. dbg.first_error,
				style = "info_label",
			}).style.single_line = false
		end
		local sw = dbg.switch_debug
		if sw then
			local sw_text = string.format(
				"Switch debug: %d power switch(es) found, %d readable, %d merged",
				sw.switches_found, sw.switches_readable, sw.switches_merged
			)
			content.add({ type = "label", caption = sw_text, style = "info_label" }).style.single_line = false
			if sw.error then
				content.add({
					type = "label",
					caption = "Switch scan error: " .. sw.error,
					style = "info_label",
				}).style.single_line = false
			end
			if sw.first_switch_info then
				content.add({
					type = "label",
					caption = "First switch: " .. sw.first_switch_info,
					style = "info_label",
				}).style.single_line = false
			end
		end
	end
end

script.on_event(defines.events.on_gui_opened, function(event)
	if event.gui_type ~= defines.gui_type.entity then return end
	local entity = event.entity
	if not (entity and entity.valid) then return end

	local pole_unit_number = get_pole_unit_number_for(entity)
	if not pole_unit_number then return end

	local data = storage.power_meters[pole_unit_number]
	if not data or not (data.pole and data.pole.valid) then return end

	-- Force a fresh (non-throttled) update so the GUI - including the debug
	-- line below - reflects the current instant rather than a value that
	-- could be up to CAPACITY_SCAN_INTERVAL_TICKS old.
	power_meter_force_full_update(pole_unit_number)

	local player = game.get_player(event.player_index)
	player.opened = nil
	build_gui(player, data.pole, data)
end)

script.on_event(defines.events.on_gui_click, function(event)
	if event.element.name == "power-meter-close-button" then
		event.element.parent.parent.destroy()
	end
end)

script.on_event(defines.events.on_gui_elem_changed, function(event)
	local element = event.element
	if element.name ~= "power-meter-signal-p" and element.name ~= "power-meter-signal-m" then
		return
	end

	local gui_name = element.parent.parent.parent.name
	local unit_number = tonumber(string.match(gui_name, "%d+"))
	if not unit_number then return end

	local data = storage.power_meters[unit_number]
	if not data then return end

	if element.name == "power-meter-signal-p" then
		data.signal_p = element.elem_value
	else
		data.signal_m = element.elem_value
	end

	power_meter_force_update(unit_number)
end)

script.on_event(defines.events.on_gui_closed, function(event)
	if event.element and string.find(event.element.name or "", "^power_meter_gui_") then
		event.element.destroy()
	end
end)
