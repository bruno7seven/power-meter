# Power Meter

A [Factorio](https://www.factorio.com) mod adding a small analog-style Power Meter. Wire it to a power pole with copper wire, then connect it to a red and/or green circuit network to broadcast that network's power production statistics.

## Credits / Attribution

Design and **all coding** for this mod was done by Anthropic's Claude AI, working from a specification provided by the mod author.  If you don't care for AI-generated code, then you have my apologies for wasting your time looking into this.

## Usage

1. Craft a Power Meter (unlocked by the vanilla **Circuit network** technology, alongside Power Switches, Programmable Speakers, etc.).
2. Place it, then connect **copper wire** from the Power Meter to any nearby power pole on the electric network you want to monitor. The electrical wiring may done automatically assuming the Power Meter is in close proximity to a power pole; otherwise, manually wire a nearby pole to the meter.  Note that the meter can't be located beyond the reach of where a medium power pole could be wired.  The Power Meter does not supply or draw power itself.
3. Connect **red and/or green circuit wire** from the Power Meter to your circuit network.  Be precise when placing circuit wires.  There are small red/green dots on the right side of the icon where the circuit wire must be attached.  If you see zeros for P or M when you're expecing non-zero values, check the connection points.
4. Open the Power Meter to choose which signals it broadcasts:
   - **Current production signal** - defaults to `signal-P`
   - **Maximum capacity signal** - defaults to `signal-M`
   - Clear either picker (click it, then right-click or press the clear button in the signal-picker window) to stop broadcasting that value.

Both values are reported in **megawatts (MW)** as whole numbers. For example, a network with capacity to produce 123 GW reports `123000` on the maximum-production signal.

## How it works

Under the hood, a Power Meter is actually two paired entities occupying the same tile:

- The part you place and wire with copper wire is a real power-pole-type entity, because Factorio only exposes electric network production statistics on entities of that type.
- Alongside it, the mod automatically creates a hidden constant-combinator-type entity, invisible except for its red/green wire connector nubs, which is what actually writes the P/M signals onto the circuit network (electric poles have no circuit output behaviour of their own). This hidden entity is created and destroyed automatically with the pole - you never place, mine, or blueprint it directly.

**Current production** is read directly from the electric network's live flow statistics (the same figures shown in the vanilla electric network info window).

**Maximum possible production** is *not* something Factorio tracks natively for a network, so the mod calculates it once per update interval by scanning the network for steam turbines, solar panels, steam engines, and accumulators, and summing each one's rated maximum power output. A few things to know about this figure:

- Solar panels are counted at their full, full-sun rating regardless of the time of day or pollution - it's a theoretical ceiling, not a live "what the sun is giving you right now" number.
- It reflects installed capacity, not fuel availability - a coal-starved power plant still counts its steam engines/turbines at full rated output.
- Current production (signal-P) is refreshed on the **Production update interval (ticks)** mod setting, default once per second (60 ticks). The max capacity scan is more expensive (it walks every generator/solar panel/etc. on the network), so it's decoupled from that setting, only kicks off once every 10 seconds, and its actual per-entity work is spread across many following ticks (batch size controlled by the **Maximum capacity scan batch size** setting) rather than done all at once - the Power Meter GUI shows "(scan in progress, updating...)" next to Maximum production while this is happening, and reuses the last completed value in the meantime.

## Signals

- Default current-production signal: `signal-P`
- Default maximum-production signal: `signal-M`
- Both are changeable per-Power-Meter via the in-game GUI, and are preserved through copy/paste (<kbd>Shift</kbd>+click tools) and blueprints.
