-- ── Constants ─────────────────────────────────────────────────────────────────

local DEFAULT_SIGNAL_P = { type = "virtual", name = "signal-P" }
local DEFAULT_SIGNAL_M = { type = "virtual", name = "signal-M" }

-- Entity types whose electric energy source contributes to the "maximum
-- possible power production" (signal-M) figure for a network. Accumulators
-- are included because their discharge limit is part of the peak power the
-- network could momentarily deliver, even though they aren't a primary
-- generator.
local PRODUCER_TYPES = { "generator", "solar-panel", "burner-generator", "accumulator" }

-- ── Pairing: create/destroy the hidden output combinator alongside the pole ──

local function signal_ids_equal(a, b)
	if a == nil or b == nil then return a == b end
	return a.type == b.type and a.name == b.name
end

local function create_paired_output(pole, tags)
	local output = pole.surface.create_entity({
		name = "power-meter-output",
		position = pole.position,
		force = pole.force,
		raise_built = false,
	})
	if not output then
		log("[power-meter] Failed to create paired power-meter-output entity at " ..
			serpent and serpent.line(pole.position) or "")
		return nil
	end
	output.destructible = false
	output.minable = false

	local signal_p = DEFAULT_SIGNAL_P
	local signal_m = DEFAULT_SIGNAL_M
	if tags then
		if tags.power_meter_signal_p ~= nil then
			signal_p = tags.power_meter_signal_p == false and nil or tags.power_meter_signal_p
		end
		if tags.power_meter_signal_m ~= nil then
			signal_m = tags.power_meter_signal_m == false and nil or tags.power_meter_signal_m
		end
	end

	storage.power_meters[pole.unit_number] = {
		pole = pole,
		output = output,
		signal_p = signal_p,
		signal_m = signal_m,
		cached_capacity_watts = 0,
		last_capacity_scan_tick = -math.huge,
	}
	storage.power_meter_outputs[output.unit_number] = pole.unit_number

	return output
end

local function register_entity(entity, tags)
	if not entity or not entity.valid then return end
	if entity.name ~= "power-meter" then return end
	if storage.power_meters[entity.unit_number] then return end
	create_paired_output(entity, tags)
end

local function unregister_by_pole_unit_number(unit_number)
	local data = storage.power_meters[unit_number]
	if not data then return end
	if data.output and data.output.valid then
		storage.power_meter_outputs[data.output.unit_number] = nil
		data.output.destroy()
	end
	storage.power_meters[unit_number] = nil
end

local function get_tags_from_event(event)
	if event.tags then
		return {
			power_meter_signal_p = event.tags.power_meter_signal_p,
			power_meter_signal_m = event.tags.power_meter_signal_m,
		}
	end
	return nil
end

script.on_event(defines.events.on_built_entity, function(event)
	register_entity(event.entity, get_tags_from_event(event))
end)
script.on_event(defines.events.on_robot_built_entity, function(event)
	register_entity(event.entity, get_tags_from_event(event))
end)
script.on_event(defines.events.script_raised_built, function(event)
	register_entity(event.entity, get_tags_from_event(event))
end)
script.on_event(defines.events.on_entity_cloned, function(event)
	if not (event.destination and event.destination.valid) then return end
	if event.destination.name ~= "power-meter" then return end
	local source_data = event.source and storage.power_meters[event.source.unit_number]
	register_entity(event.destination, nil)
	if source_data then
		local dest_data = storage.power_meters[event.destination.unit_number]
		if dest_data then
			dest_data.signal_p = source_data.signal_p
			dest_data.signal_m = source_data.signal_m
		end
	end
end)

script.on_event(defines.events.on_entity_settings_pasted, function(event)
	if event.destination.name ~= "power-meter" then return end
	local source_data = storage.power_meters[event.source.unit_number]
	local dest_data = storage.power_meters[event.destination.unit_number]
	if source_data and dest_data then
		dest_data.signal_p = source_data.signal_p
		dest_data.signal_m = source_data.signal_m
	end
end)

local function cleanup(entity)
	if not (entity and entity.valid and entity.unit_number) then return end
	if entity.name == "power-meter" then
		unregister_by_pole_unit_number(entity.unit_number)
	end
end

script.on_event(defines.events.on_entity_died, function(event) cleanup(event.entity) end)
script.on_event(defines.events.on_robot_pre_mined, function(event) cleanup(event.entity) end)
script.on_event(defines.events.on_pre_player_mined_item, function(event) cleanup(event.entity) end)
script.on_event(defines.events.script_raised_destroy, function(event) cleanup(event.entity) end)

-- ── Blueprints: persist the chosen P/M signals as entity tags ────────────────

script.on_event(defines.events.on_player_setup_blueprint, function(event)
	local player = game.get_player(event.player_index)
	if not player then return end

	local blueprint = player.blueprint_to_setup
	if not blueprint or not blueprint.valid_for_read then
		blueprint = player.cursor_stack
	end
	if not blueprint or not blueprint.valid_for_read then return end

	local mapping = event.mapping.get()
	for blueprint_index, entity in pairs(mapping) do
		if entity.valid and entity.name == "power-meter" then
			local data = storage.power_meters[entity.unit_number]
			if data then
				blueprint.set_blueprint_entity_tag(blueprint_index, "power_meter_signal_p", data.signal_p or false)
				blueprint.set_blueprint_entity_tag(blueprint_index, "power_meter_signal_m", data.signal_m or false)
			end
		end
	end
end)

-- ── Reading the electric network ─────────────────────────────────────────────

-- Sums the "output" (production) side of the pole's electric network flow
-- statistics and converts it to watts. get_flow_count() values are
-- normalised per-tick for electric networks, so we scale by 60 ticks/second.
-- Note: defines.flow_precision_index has no "one_second" member - the finest
-- granularity available is five_seconds.
local function compute_production_watts(pole)
	local ok, stats = pcall(function() return pole.electric_network_statistics end)
	if not ok or not stats then return 0 end

	local total = 0
	for name, _ in pairs(stats.output_counts) do
		local ok2, flow = pcall(function()
			return stats.get_flow_count({
				name = name,
				precision_index = defines.flow_precision_index.five_seconds,
				count = false,
				category = "output",
			})
		end)
		if ok2 and flow then
			total = total + flow
		end
	end
	return total * 60
end

-- A sanity ceiling (100 TW) for any single producer's contribution to the
-- capacity estimate. Guards against a prototype reporting an unset/
-- "unlimited" sentinel value, which would otherwise blow well past the
-- signed 32-bit range of a circuit signal and break the write below.
local MAX_SANE_PRODUCER_WATTS = 1e14

local function get_scan_radius()
	local setting = settings.global["power-meter-capacity-scan-radius"]
	return (setting and setting.value) or 500
end

-- Factorio distinguishes an "electric sub-network" (one continuous run of
-- copper wire) from the broader "electric network" (multiple sub-networks
-- stitched together by power switches). LuaEntity::electric_network_id only
-- identifies an entity's local sub-network, but flow statistics (used for
-- current production) aggregate across the whole merged network. So on any
-- base using power switches, comparing electric_network_id alone misses
-- generators sitting in a different, switch-connected sub-network. This
-- walks power switches to find every sub-network ID actually merged into
-- the same electric network as the pole - but only through switches that
-- are currently ON: an open switch still reports a valid (distinct) network
-- ID on each side even though no power is flowing through it, so merging
-- unconditionally would incorrectly pull in disconnected sub-networks (e.g.
-- generators intentionally switched off).
local function find_merged_sub_network_ids(surface, starting_id)
	local known = { [starting_id] = true }
	local dbg = { switches_found = 0, switches_readable = 0, switches_merged = 0, first_switch_info = nil }

	-- Unlike the producer scan, this is NOT area-bound: power switches are
	-- comparatively rare (a handful on even a very large base, versus
	-- potentially thousands of generators), so scanning the whole surface
	-- for them is cheap.
	local ok, switches = pcall(function()
		return surface.find_entities_filtered({ type = "power-switch" })
	end)
	if not ok then
		dbg.error = tostring(switches)
		return known, dbg
	end
	dbg.switches_found = #switches

	-- Repeat until a full pass adds nothing new, so switches are picked up
	-- regardless of the order find_entities_filtered happens to return them
	-- in (a chain of several switches may need more than one pass to fully
	-- propagate). Bounded to guard against a pathological number of passes.
	for _ = 1, 10 do
		local added_any = false
		for _, sw in pairs(switches) do
			if sw.valid and sw.power_switch_state then
				local ok1, left = pcall(function()
					return sw.get_wire_connector(defines.wire_connector_id.power_switch_left_copper, false)
				end)
				local ok2, right = pcall(function()
					return sw.get_wire_connector(defines.wire_connector_id.power_switch_right_copper, false)
				end)
				local left_id = ok1 and left and left.network_id
				local right_id = ok2 and right and right.network_id

				if dbg.first_switch_info == nil then
					dbg.first_switch_info = string.format(
						"ok1=%s left=%s left_id=%s | ok2=%s right=%s right_id=%s",
						tostring(ok1), tostring(left), tostring(left_id),
						tostring(ok2), tostring(right), tostring(right_id)
					)
				end

				if left_id and left_id ~= 0 and right_id and right_id ~= 0 then
					dbg.switches_readable = dbg.switches_readable + 1
					if known[left_id] and not known[right_id] then
						known[right_id] = true
						added_any = true
						dbg.switches_merged = dbg.switches_merged + 1
					elseif known[right_id] and not known[left_id] then
						known[left_id] = true
						added_any = true
						dbg.switches_merged = dbg.switches_merged + 1
					end
				end
			end
		end
		if not added_any then break end
	end
	return known, dbg
end

local function get_scan_batch_size()
	local setting = settings.global["power-meter-capacity-scan-batch-size"]
	return (setting and setting.value) or 500
end

-- Reads one producer entity's maximum rated output, in Joules/tick (see the
-- x60 conversion where totals are finalized below).
local function get_producer_watts_per_tick(e)
	if e.type == "accumulator" then
		-- An accumulator's charge/discharge rate is a genuine, finite flow
		-- limit. Deliberately called with no quality argument (defaults to
		-- normal) - passing e.quality explicitly has been unreliable
		-- (Invalid QualityID errors reported against this same API in
		-- 2.0), and since the whole call is behind one pcall, a bad
		-- argument here would silently zero out every producer.
		local esp = e.prototype.electric_energy_source_prototype
		if not esp then return nil end
		return esp.get_output_flow_limit()
	else
		-- Solar panels, generators, and burner generators are NOT
		-- meaningfully flow-capped by their energy source -
		-- get_output_flow_limit() was found to return an effectively
		-- unlimited sentinel (~1.8e308) for solar panels too, not just
		-- generators. get_max_energy_production (falling back to the
		-- older, generator-specific get_max_power_output) is the correct
		-- rating for all three. The two attempts are pcall'd independently
		-- so a hard error in the first doesn't prevent trying the second.
		local ok1, prod = pcall(function() return e.prototype.get_max_energy_production() end)
		if ok1 and prod and prod > 0 then return prod end
		local ok2, output = pcall(function() return e.prototype.get_max_power_output() end)
		if ok2 then return output end
		return nil
	end
end

-- Begins a new maximum-production scan for this Power Meter. The expensive
-- part - reading a rating off every matching producer entity - is NOT done
-- here; it's spread across subsequent ticks by step_capacity_scan() below,
-- processing a bounded batch each tick (size set by the
-- "power-meter-capacity-scan-batch-size" setting) rather than doing
-- potentially tens of thousands of entities in a single tick. Finding the
-- candidate entities themselves is a single, fast, engine-side spatial
-- query and isn't chunked.
--
-- The producer search is bounded to a square area around the pole (radius
-- set by "power-meter-capacity-scan-radius") rather than the whole surface
-- by default. Without that bound, this would scan every matching entity on
-- the entire explored map - including ones on completely unrelated
-- networks - which on a large base can mean tens of thousands of entities
-- re-scanned every interval for a single meter. A very spread-out network
-- may be undercounted at the default radius; increase the setting (0 = no
-- limit) if that happens.
local function start_capacity_scan(pole, data)
	local network_id = pole.electric_network_id
	local debug = { network_id = network_id, in_range = 0, on_network = 0, contributed = 0, errored = 0 }
	if not network_id then
		data.cached_capacity_watts = 0
		data.capacity_debug = debug
		data.last_capacity_scan_tick = game.tick
		return
	end

	local radius = get_scan_radius()
	local pos = pole.position
	local producer_filter = { type = PRODUCER_TYPES }
	if radius > 0 then
		producer_filter.area = {
			{ pos.x - radius, pos.y - radius },
			{ pos.x + radius, pos.y + radius },
		}
	end

	local network_ids, switch_debug = find_merged_sub_network_ids(pole.surface, network_id)
	debug.sub_networks = 0
	for _ in pairs(network_ids) do debug.sub_networks = debug.sub_networks + 1 end
	debug.switch_debug = switch_debug

	local ok, entities = pcall(function() return pole.surface.find_entities_filtered(producer_filter) end)
	if not ok then entities = {} end
	debug.in_range = #entities

	data.capacity_scan = {
		entities = entities,
		network_ids = network_ids,
		index = 1,
		total = 0,
		debug = debug,
	}
end

-- Processes up to one batch's worth of the in-progress scan started by
-- start_capacity_scan(). Safe to call every tick - it's a cheap no-op when
-- there's nothing in progress.
local function step_capacity_scan(data)
	local scan = data.capacity_scan
	if not scan then return end

	local entities = scan.entities
	local batch_size = get_scan_batch_size()
	local last_index = math.min(scan.index + batch_size - 1, #entities)

	for i = scan.index, last_index do
		local e = entities[i]
		if e.valid and scan.network_ids[e.electric_network_id] then
			scan.debug.on_network = scan.debug.on_network + 1
			local ok, watts = pcall(get_producer_watts_per_tick, e)
			if ok and watts and watts > 0 and watts <= MAX_SANE_PRODUCER_WATTS then
				scan.total = scan.total + watts
				scan.debug.contributed = scan.debug.contributed + 1
			else
				scan.debug.errored = scan.debug.errored + 1
				if scan.debug.first_error == nil then
					scan.debug.first_error = string.format(
						"%s: ok=%s watts=%s", e.name, tostring(ok), tostring(watts)
					)
				end
			end
		end
	end
	scan.index = last_index + 1

	if scan.index > #entities then
		-- Finished. Like get_flow_count() (used for current production),
		-- these per-entity rating methods return Joules per TICK, not
		-- Watts - confirmed by earlier testing where entities were
		-- "contributing" successfully but the total still rounded down to
		-- 0 MW, consistent with the raw values being ~60x too small.
		data.cached_capacity_watts = scan.total * 60
		data.capacity_debug = scan.debug
		data.last_capacity_scan_tick = game.tick
		data.capacity_scan = nil
	end
end

-- ── Writing the output combinator's signals ──────────────────────────────────

-- Circuit signal values are signed 32-bit integers. Clamp defensively so a
-- runaway calculation can never overflow into a nonsense (e.g. negative)
-- signal value or make the LogisticFilter write below fail outright.
local INT32_MAX = 2147483647

local function clamp_to_signal_range(value)
	if value > INT32_MAX then return INT32_MAX end
	if value < -INT32_MAX then return -INT32_MAX end
	return value
end

local function set_output_signals(output_entity, entries)
	local behavior = output_entity.get_control_behavior()
	if not behavior then return end

	local ok, err = pcall(function()
		if behavior.sections_count == 0 then
			behavior.add_section()
		end
		local section = behavior.get_section(1)
		local slot = 1
		for _, entry in ipairs(entries) do
			-- A SignalFilter with a non-zero min must specify a concrete
			-- quality - leaving it unset defaults to an "any quality"
			-- condition, which the game rejects for non-zero values with
			-- "Can't specify non zero request with non trivial item filter
			-- condition." Virtual signals and fluids don't really have a
			-- quality, but the field still needs a definite value.
			local value = {
				type = entry.signal.type,
				name = entry.signal.name,
				quality = entry.signal.quality or "normal",
			}
			section.set_slot(slot, { value = value, min = clamp_to_signal_range(entry.count) })
			slot = slot + 1
		end
		-- Clear any leftover slots from a previous update (e.g. the player
		-- just cleared one of the two signal pickers).
		local filters_count = section.filters_count or 0
		for i = slot, filters_count do
			section.clear_slot(i)
		end
	end)

	if not ok then
		log("[power-meter] Failed to write output signals: " .. tostring(err))
	end
end

-- ── Per-interval update ───────────────────────────────────────────────────────

local function get_capacity_scan_interval()
	local setting = settings.global["power-meter-capacity-scan-interval-ticks"]
	return (setting and setting.value) or 600
end

local function update_power_meter(unit_number, data)
	local pole = data.pole
	if not (pole and pole.valid) then
		storage.power_meters[unit_number] = nil
		return
	end
	if not (data.output and data.output.valid) then
		unregister_by_pole_unit_number(unit_number)
		return
	end

	local connected = pole.electric_network_id ~= nil
	local production_mw = 0
	local capacity_mw = 0

	if connected then
		production_mw = math.floor(compute_production_watts(pole) / 1000000 + 0.5)

		-- Whether/when to (re)run the capacity scan is decided independently
		-- by the on_tick handler below (governed by its own
		-- "power-meter-capacity-scan-interval-ticks" setting), not here.
		-- capacity_mw always reflects the last *completed* scan; a scan in
		-- progress doesn't block P updates, which continue on this
		-- (separately configurable) interval regardless.
		capacity_mw = math.floor(data.cached_capacity_watts / 1000000 + 0.5)
	end

	local entries = {}
	if data.signal_p then
		table.insert(entries, { signal = data.signal_p, count = production_mw })
	end
	if data.signal_m then
		table.insert(entries, { signal = data.signal_m, count = capacity_mw })
	end

	set_output_signals(data.output, entries)

	data.last_production_mw = production_mw
	data.last_capacity_mw = capacity_mw
	data.last_connected = connected
end

local function get_update_interval()
	local setting = settings.global["power-meter-update-interval-ticks"]
	return (setting and setting.value) or 60
end

local function register_tick_handler()
	script.on_nth_tick(get_update_interval(), function()
		for unit_number, data in pairs(storage.power_meters) do
			update_power_meter(unit_number, data)
		end
	end)
end

-- Drives any in-progress capacity scans (see start_capacity_scan /
-- step_capacity_scan above), a bounded batch per meter per tick. This is
-- how scan work gets spread out instead of happening all at once: a scan
-- started in update_power_meter() above doesn't finish there, it just
-- kicks off, and this handler chips away at it over the following ticks.
-- Cheap no-op for any meter with nothing in progress. Registered directly
-- (rather than through power_meter_register_tick_handler) since on_tick is
-- an ordinary event key, not subject to the one-handler-per-mod
-- restriction that on_init/on_load/on_nth_tick have.
-- Owns both starting new capacity scans (on its own
-- "power-meter-capacity-scan-interval-ticks" cadence, independent of the
-- P-signal "power-meter-update-interval-ticks" setting) and stepping any
-- scan already in progress (a bounded batch per meter per tick - see
-- start_capacity_scan/step_capacity_scan above). Cheap no-op for any meter
-- that's neither due for a new scan nor mid-scan.
script.on_event(defines.events.on_tick, function()
	local scan_interval = get_capacity_scan_interval()
	for _, data in pairs(storage.power_meters) do
		if data.capacity_scan then
			step_capacity_scan(data)
		elseif data.pole and data.pole.valid and data.pole.electric_network_id
			and game.tick - data.last_capacity_scan_tick >= scan_interval then
			start_capacity_scan(data.pole, data)
		end
	end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
	if event.setting == "power-meter-update-interval-ticks" then
		script.on_nth_tick(nil)
		register_tick_handler()
	end
end)

-- Factorio only allows one script.on_init and one script.on_load handler
-- per mod, so control.lua owns both and calls this to (re)register our
-- on_nth_tick handler, rather than this file registering its own.
power_meter_register_tick_handler = register_tick_handler

-- Exposed so script/gui.lua can force an immediate refresh after the player
-- changes a signal picker, rather than waiting for the next interval.
function power_meter_force_update(unit_number)
	local data = storage.power_meters[unit_number]
	if data then
		update_power_meter(unit_number, data)
	end
end

-- Like the above, but also bypasses the capacity scan's throttle so the
-- Power Meter GUI can show fresh diagnostics the moment it's opened, rather
-- than a value that's up to CAPACITY_SCAN_INTERVAL_TICKS old.
function power_meter_force_full_update(unit_number)
	local data = storage.power_meters[unit_number]
	if data then
		data.last_capacity_scan_tick = -math.huge
		update_power_meter(unit_number, data)
	end
end
