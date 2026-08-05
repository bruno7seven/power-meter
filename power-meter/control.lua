local function pm_dev_mode()
	local freeplay = remote.interfaces["freeplay"]
	if freeplay then
		if freeplay["set_skip_intro"] then
			remote.call("freeplay", "set_skip_intro", true)
		end
		if freeplay["set_disable_crashsite"] then
			remote.call("freeplay", "set_disable_crashsite", true)
		end
	end
	remote.call("freeplay", "set_created_items", {
		["power-meter"] = 10,
		["small-electric-pole"] = 10,
		["medium-electric-pole"] = 10,
		["steam-engine"] = 5,
		["boiler"] = 5,
		["coal"] = 50,
		["construction-robot"] = 10,
	})
end

require("script.gui")
require("script.events")

script.on_init(function()
	storage.power_meters = {}
	storage.power_meter_outputs = {}
	if settings.startup["power-meter-dev-mode"].value then
		pm_dev_mode()
	end
	power_meter_register_tick_handler()
end)

script.on_load(function()
	power_meter_register_tick_handler()
end)
