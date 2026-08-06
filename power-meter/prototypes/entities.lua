-- Power Meter is built from TWO paired entities that occupy the same tile:
--
--   1. "power-meter"        - the entity the player places, sees, and wires
--                              with COPPER wire to a power pole. It is a real
--                              electric-pole prototype (copied from the small
--                              electric pole) because Factorio only exposes
--                              LuaEntity::electric_network_statistics on
--                              entities of type "electric-pole".
--
--   2. "power-meter-output" - an invisible helper entity, copied from the
--                              constant combinator, spawned automatically
--                              alongside every "power-meter" (see
--                              script/events.lua). It exists purely so we
--                              have a real combinator control behaviour to
--                              write the P/M signals onto - electric poles
--                              have no such control behaviour of their own.
--                              Its body and status LED are made fully
--                              transparent; only its red/green wire
--                              connector points remain visible, right where
--                              a normal combinator's would be.
--
-- Players never place "power-meter-output" directly - it has no item and no
-- recipe. See script/events.lua for how the two are created/paired/removed
-- together, and how the P/M values are written to its output.

-- ── 1. The visible pole ──────────────────────────────────────────────────────

local power_meter = flib.copy_prototype(data.raw["electric-pole"][ "small-electric-pole"], "power-meter")

power_meter.icon = "__power-meter__/graphics/icons/power-meter.png"
power_meter.icon_size = 64
power_meter.icon_mipmaps = nil

power_meter.collision_box = { { -0.3, -0.3 }, { 0.3, 0.3 } }
power_meter.selection_box = { { -0.4, -0.4 }, { 0.4, 0.4 } }

-- Small, round, wall-meter-style sprite. Source art is 320x320px; scale is
-- tuned to render at roughly one tile across in-world, similar in footprint
-- to a Decider Combinator. Adjust `scale` here if it looks too big/small
-- once placed in-game.
-- ElectricPole's `pictures` field is a RotatedSprite, which requires
-- direction_count even when there's only one frame (our meter is round and
-- looks identical from every rotation, so direction_count = 1 reuses the
-- same frame for all directions).
power_meter.pictures = {
	filename = "__power-meter__/graphics/entities/power-meter.png",
	width = 320,
	height = 320,
	direction_count = 1,
	scale = 0.125,
	shift = { 0, 0 },
}

-- The inherited small-electric-pole prototype defines one wire connection
-- point per picture direction, so with direction_count = 1 above we must
-- also cut connection_points down to a single entry or the game rejects the
-- prototype ("Count of wire positions doesn't match the count of pictures").
-- The offset below points at the copper stud drawn near the base of the
-- meter's art; nudge it here if the wire doesn't line up visually in-game.
power_meter.connection_points = {
	{
		wire = { copper = { 0, 0.46 } },
		shadow = { copper = { 0, 0.46 } },
	},
}

-- This is a probe, not a real supply point: it should never wirelessly power
-- nearby machines or auto-link to other poles. The player must deliberately
-- run a copper wire to it, same as connecting two poles by hand.
power_meter.supply_area_distance = 0.01
power_meter.maximum_wire_distance = 9

power_meter.minable = { mining_time = 0.2, result = "power-meter" }
power_meter.max_health = 50

-- The pole and its hidden paired combinator (below) occupy the same tile.
-- Give the pole a much higher selection priority so ordinary clicks -
-- mining, opening its GUI, etc. - always resolve to it rather than the
-- hidden entity. Wire connector nubs are hit-tested separately from general
-- entity selection, so this doesn't affect the ability to drag circuit
-- wires onto the hidden combinator's connectors.
power_meter.selection_priority = 100

data:extend({ power_meter })

-- ── 2. The hidden circuit-output helper ──────────────────────────────────────

local power_meter_output = flib.copy_prototype(data.raw["constant-combinator"]["constant-combinator"], "power-meter-output")

power_meter_output.icon = "__power-meter__/graphics/icons/power-meter.png"
power_meter_output.icon_size = 64
power_meter_output.icon_mipmaps = nil

-- No collision at all - it must never block the paired pole (or anything
-- else) from occupying the same tile.
power_meter_output.collision_box = { { 0, 0 }, { 0, 0 } }
power_meter_output.collision_mask = { layers = {} }

-- Never placed, blueprinted, or mined directly by the player - it is fully
-- managed by script, created/destroyed alongside its paired "power-meter".
power_meter_output.flags = {
	"placeable-off-grid",
	"not-on-map",
	"not-blueprintable",
	"not-deconstructable",
	"not-flammable",
	"no-copy-paste",
	"not-upgradable",
	"hide-alt-info",
}
power_meter_output.minable = nil

-- Positioned as a small zone to the right of the meter face, deliberately
-- NOT overlapping the pole's selection_box above. Two fully-overlapping
-- selectable entities on one tile is ambiguous for the game to resolve, so
-- instead: click the round dial to select/mine the pole, click just to its
-- right to reach the hidden combinator's wire connector.
power_meter_output.selection_box = { { 0.45, -0.15 }, { 0.75, 0.15 } }
-- Lowest priority so it never wins general entity selection over the pole
-- (see power_meter.selection_priority above) - kept as a second line of
-- defense even with non-overlapping selection boxes.
power_meter_output.selection_priority = 0

-- Explicitly place the circuit wire connector at that same offset (one
-- entry per inherited picture direction) instead of leaving it at whatever
-- position the original, much larger constant-combinator sprite used.
power_meter_output.circuit_wire_connection_points = {
	{ wire = { red = { 0.6, 0 }, green = { 0.6, 0 } }, shadow = { red = { 0.6, 0 }, green = { 0.6, 0 } } },
	{ wire = { red = { 0.6, 0 }, green = { 0.6, 0 } }, shadow = { red = { 0.6, 0 }, green = { 0.6, 0 } } },
	{ wire = { red = { 0.6, 0 }, green = { 0.6, 0 } }, shadow = { red = { 0.6, 0 }, green = { 0.6, 0 } } },
	{ wire = { red = { 0.6, 0 }, green = { 0.6, 0 } }, shadow = { red = { 0.6, 0 }, green = { 0.6, 0 } } },
}

-- Hide the combinator body and status LED - we only want its red/green wire
-- connector nubs to be visible, so the round meter art isn't obscured by a
-- second overlapping entity sprite. Rather than reconstruct the sprite
-- tables from scratch (risking mismatched dimensions), we keep the proven,
-- inherited sprite data and simply drive its alpha to zero.
local function make_invisible(sprite_4way)
	if not sprite_4way then return end
	for _, dir in pairs({ "north", "east", "south", "west", "sheet" }) do
		if sprite_4way[dir] then
			sprite_4way[dir].tint = { r = 1, g = 1, b = 1, a = 0 }
		end
	end
end

make_invisible(power_meter_output.sprites)
make_invisible(power_meter_output.activity_led_sprites)
if power_meter_output.activity_led_light then
	power_meter_output.activity_led_light.intensity = 0
end

data:extend({ power_meter_output })
