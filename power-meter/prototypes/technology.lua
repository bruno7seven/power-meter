-- Power Meter doesn't get its own technology node. Like Power Switches and
-- Programmable Speakers, it simply becomes available once the player has
-- researched the vanilla "Circuit network" technology.
local circuit_network_tech = data.raw["technology"]["circuit-network"]

if circuit_network_tech then
	table.insert(circuit_network_tech.effects, {
		type = "unlock-recipe",
		recipe = "power-meter",
	})
else
	log("[power-meter] Could not find vanilla 'circuit-network' technology to attach the Power Meter recipe to.")
end
