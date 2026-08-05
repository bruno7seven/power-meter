local power_meter_recipe = {
	type = "recipe",
	name = "power-meter",
	ingredients = {
		{ type = "item", name = "electronic-circuit", amount = 2 },
		{ type = "item", name = "copper-cable",        amount = 2 },
		{ type = "item", name = "iron-plate",          amount = 2 },
	},
	enabled = false,
	results = { {
		type = "item",
		name = "power-meter",
		amount = 1,
	} },
}

data:extend({
	power_meter_recipe,
})
