data:extend({
	{
		type = "bool-setting",
		name = "power-meter-dev-mode",
		setting_type = "startup",
		default_value = false,
		order = "a",
	},
	{
		type = "int-setting",
		name = "power-meter-update-interval-ticks",
		setting_type = "runtime-global",
		default_value = 60,
		minimum_value = 6,
		maximum_value = 3600,
		order = "b",
	},
	{
		type = "int-setting",
		name = "power-meter-capacity-scan-radius",
		setting_type = "runtime-global",
		default_value = 500,
		minimum_value = 0,
		maximum_value = 50000,
		order = "c",
	},
})
