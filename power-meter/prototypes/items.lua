-- Based on the small electric pole's item so we inherit correct pole-item
-- behaviour (stack size, place behaviour, etc.), then point it at our own
-- entity and icon.
local power_meter_item = flib.copy_prototype(data.raw["item"]["small-electric-pole"], "power-meter")

power_meter_item.icon = "__power-meter__/graphics/icons/power-meter.png"
power_meter_item.icon_size = 64
power_meter_item.place_result = "power-meter"
power_meter_item.order = "z[power-meter]"
power_meter_item.subgroup = "circuit-network"

data:extend({ power_meter_item })
