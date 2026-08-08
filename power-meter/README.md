# Power Meter

A [Factorio](https://www.factorio.com) mod adding a small analog-style Power Meter. Wire it to a power pole with copper wire, then connect it to a red and/or green circuit network to broadcast that network's power production statistics.

## Credits / Attribution

Design and all coding/documentation for this mod were done by Anthropic's Claude AI, working from a specification provided by the mod author, in the same collaborative style as the companion mod [Analytical Combinator](https://mods.factorio.com/mod/analytical-combinator).

## Usage

1. Craft a Power Meter (unlocked by the vanilla **Circuit network** technology, alongside Power Switches and Programmable Speakers).
2. Place it, then connect **copper wire** from the Power Meter to any power pole on the electric network you want to monitor. The Power Meter does not supply or draw power itself, and it will not automatically link to nearby poles - you must wire it in by hand, just like connecting two poles together.
3. Connect **red and/or green circuit wire** from the Power Meter to your circuit network.
4. Open the Power Meter to choose which signals it broadcasts:
   - **Current production signal** - defaults to `signal-P`
   - **Maximum production signal** - defaults to `signal-M`
   - Clear either picker (click it, then right-click or press the clear button in the signal-picker window) to stop broadcasting that value.

Both values are reported in **megawatts (MW)** as whole numbers. For example, a network producing 123 GW reports `123000` on the maximum-production signal.

## How it works

Under the hood, a Power Meter is actually two paired entities occupying the same tile:

- The part you place and wire with copper wire is a real power-pole-type entity, because Factorio only exposes electric network production statistics (`LuaEntity::electric_network_statistics`) on entities of that type.
- Alongside it, the mod automatically creates a hidden constant-combinator-type entity, invisible except for its red/green wire connector nubs, which is what actually writes the P/M signals onto the circuit network (electric poles have no circuit output behaviour of their own). This hidden entity is created and destroyed automatically with the pole - you never place, mine, or blueprint it directly.

**Current production** is read directly from the electric network's live flow statistics (the same figures shown in the vanilla electric network info window).

**Maximum possible production** is *not* something Factorio tracks natively for a network, so the mod estimates it once per update interval by scanning the network for generators, solar panels, burner generators, and accumulators, and summing each one's rated maximum power output. A few things to know about this figure:

- Solar panels are counted at their full, full-sun rating regardless of the time of day or pollution - it's a theoretical ceiling, not a live "what the sun is giving you right now" number.
- It reflects installed capacity, not fuel availability - a coal-starved power plant still counts its steam engines/turbines at full rated output.
- Current production (signal-P) is refreshed on the **Update interval (ticks)** mod setting, default once per second (60 ticks). The capacity scan is more expensive (it walks every generator/solar panel/etc. on the network), so it's decoupled from that setting, only kicks off once every 10 seconds, and its actual per-entity work is spread across many following ticks (batch size controlled by the **Maximum production scan batch size** setting) rather than done all at once - the Power Meter GUI shows "(scan in progress, updating...)" next to Maximum production while this is happening, and reuses the last completed value in the meantime.

## Known limitations / things worth testing

A few areas are newer, best-effort engineering that may still need tuning:

- The exact visual scale/position of the meter sprite and its copper-wire attachment point may need adjusting once seen in-game.
- The red/green wire connector nubs on the hidden helper entity use their inherited default position, which may not sit perfectly flush against the round meter art.
- If you ever see two separate entities highlighted when hovering the same tile, that's the paired pole + hidden combinator - let the mod author know and we can look at tightening that up further.

## Signals

- Default current-production signal: `signal-P`
- Default maximum-production signal: `signal-M`
- Both are changeable per-Power-Meter via the in-game GUI, and are preserved through copy/paste (<kbd>Shift</kbd>+click tools) and blueprints.
