"""
Economy & Progression Simulator for Unwrap 1,000,000 Gifts (v3.0 Shared Co-op Toy-Factory Edition)

Target completion times:
  1P Free:   3.0 - 4.2 hours
  2P Free:   2.2 - 3.0 hours
  4P Free:   1.6 - 2.3 hours
  1P P2Skip: 0.8 - 1.3 hours

Checks:
  - Exact v3.0 Shared Co-op Toy-Factory formulas (GameConfig.GetSharedFactoryStats + Overdrive)
  - Sequential tool progression (Tool 1..7 unlock timestamps)
  - Late-game money sink health (meaningful sinks between 60% and 100% progress:
    Tool 7, ToyTrain, StarlightArch, GoldenPolisher, Overdrive)
"""
import math

TOTAL_GIFTS = 1_000_000

# 7 Sequential Tools: (name, power_per_swing, swings_per_sec, cost)
TOOLS = [
    ("Bare Hands",           1.0,  1.40,          0),
    ("Safety Scissors",      2.0,  1.55,        260),
    ("Ribbon Cutter",        4.2,  1.70,      3_200),
    ("Box Opener",           8.5,  1.85,     32_000),
    ("Air Shredder",        16.0,  2.00,    280_000),
    ("Magic Unwrap Wand",   30.0,  2.15,  2_400_000),
    ("Starlight Mega Beam", 55.0,  2.30, 18_000_000),
]

# 5 Personal Upgrades: (base_cost, growth, max_level)
PERSONAL_UPGRADES = {
    "CarryCapacity": (50,   1.76, 20),  # 10 + lvl*6
    "ToyValue":      (85,   2.02, 18),  # 1.6 * 1.25^lvl
    "UnwrapSpeed":   (105,  1.95, 15),  # 1.0 + lvl*0.10
    "WalkSpeed":     (70,   1.78, 12),  # 22 + lvl*2.2
    "ToyLuck":       (125,  2.06, 14),  # Rare(3x) & Legendary(10x)
}

# 7 Shared Co-op Factory Modules: (base_cost, growth, max_level, requires_belt)
FACTORY_MODULES = {
    "ConveyorBelt":   (350,     12.0,  4, False),  # speed mult: 1.0 / 1.75 / 2.75 / 4.2
    "GiftFeeder":     (450,     2.45, 10, True),   # feederRate = (1.4 + lv*2.2) * 1.24^lv * beltSpeed
    "ElfWorkbenches": (320,     2.65,  6, True),   # elfCap = lv * 3.2 * 1.25^(lv-1)
    "RibbonSlicer":   (1_800,   2.75,  8, True),   # slicerCap = 7.5 * 1.42^lv
    "GoldenPolisher": (14_000,  2.95,  8, True),   # valueMult *= (1 + lv*0.25)
    "StarlightArch":  (220_000, 3.40,  6, True),   # valueMult *= (1 + lv*0.55)
    "ToyTrain":       (950_000, 3.80,  6, False),  # GPS = 28 * lv * 1.45^(lv-1)
}

BELT_SPEED_MULTS = [0.0, 1.0, 1.75, 2.75, 4.2]
OVERDRIVE_BASE_COST = 2_500
OVERDRIVE_DURATION = 30.0
OVERDRIVE_MULT = 3.0


def personal_cost(key, current_lvl):
    base, growth, max_lvl = PERSONAL_UPGRADES[key]
    if current_lvl >= max_lvl:
        return math.inf
    return int(round(base * (growth ** current_lvl)))


def factory_cost(key, current_lvl):
    base, growth, max_lvl, _ = FACTORY_MODULES[key]
    if current_lvl >= max_lvl:
        return math.inf
    return int(round(base * (growth ** current_lvl)))


def overdrive_cost(uses, toy_value_lv):
    return int(round(OVERDRIVE_BASE_COST * (1.42 ** uses) * (1.16 ** toy_value_lv)))


def expected_luck_mult(luck_lvl, has_2x_luck=False, in_magic_event=False):
    mult = (2.0 if has_2x_luck else 1.0) * (2.0 if in_magic_event else 1.0)
    leg = min(0.18, (0.012 + luck_lvl * 0.0065) * mult)
    rare = min(0.45, (0.08 + luck_lvl * 0.020) * mult)
    norm = max(0.0, 1.0 - rare - leg)
    return norm * 1.0 + rare * 3.0 + leg * 10.0


def shared_factory_stats(f_lvl, has_golden_master=False, in_overdrive=False):
    belt_lv = f_lvl["ConveyorBelt"]
    feeder_lv = f_lvl["GiftFeeder"]
    elf_lv = f_lvl["ElfWorkbenches"]
    slicer_lv = f_lvl["RibbonSlicer"]
    polish_lv = f_lvl["GoldenPolisher"]
    star_lv = f_lvl["StarlightArch"]
    train_lv = f_lvl["ToyTrain"]

    belt_speed = BELT_SPEED_MULTS[belt_lv]
    feeder_rate = ((1.4 + feeder_lv * 2.2) * (1.24 ** feeder_lv) * belt_speed) if belt_lv > 0 else 0.0
    elf_cap = (elf_lv * 3.2 * (1.25 ** max(0, elf_lv - 1))) if elf_lv > 0 else 0.0
    slicer_cap = (7.5 * (1.42 ** slicer_lv)) if slicer_lv > 0 else 0.0
    unwrap_cap = elf_cap + slicer_cap
    if has_golden_master and belt_lv > 0:
        unwrap_cap = (unwrap_cap + 6.0) * 1.35

    belt_gps = min(feeder_rate, unwrap_cap)
    train_gps = (28.0 * train_lv * (1.45 ** (train_lv - 1))) if train_lv > 0 else 0.0
    od_mult = OVERDRIVE_MULT if in_overdrive else 1.0
    total_gps = (belt_gps + train_gps) * od_mult

    val_mult = 1.0
    if polish_lv > 0:
        val_mult *= (1.0 + polish_lv * 0.25)
    if star_lv > 0:
        val_mult *= (1.0 + star_lv * 0.55)

    return {
        "feeder_rate": feeder_rate,
        "unwrap_cap": unwrap_cap,
        "belt_gps": belt_gps * od_mult,
        "train_gps": train_gps * od_mult,
        "total_gps": total_gps,
        "val_mult": val_mult,
    }


def simulate(num_players=1, p2skip=False, include_events=True):
    gifts_left = float(TOTAL_GIFTS)
    players = []
    for _ in range(num_players):
        players.append({
            "cash": 0.0,
            "tool": 0,
            "lvl": {k: 0 for k in PERSONAL_UPGRADES},
            "tool_times": [(1, 0.0)],  # (1-based tier, minutes)
        })

    factory = {k: 0 for k in FACTORY_MODULES}
    overdrive_uses = 0
    overdrive_end = 0.0

    # GamePasses (1P P2Skip owns all 4 passes)
    speed_pass = 2.0 if p2skip else 1.0
    auto_deliver = p2skip
    golden_master = p2skip
    luck_pass = p2skip

    dt = 2.0
    t = 0.0

    # Tracking sinks & milestones between 60% and 100%
    late_game_purchases = []  # (pct, min, desc, cost)
    milestones_hit = {}
    last_mystery_t = 120.0
    mystery_speed_end = 0.0

    while gifts_left > 0 and t < 3600 * 12:
        t += dt
        progress = 1.0 - (gifts_left / TOTAL_GIFTS)
        pct = progress * 100.0

        for m in (25, 50, 60, 75, 90):
            if pct >= m and m not in milestones_hit:
                milestones_hit[m] = (round(t / 60.0, 1), dict(factory), players[0]["tool"] + 1, overdrive_uses)

        # Periodic Events (Christmas Morning Magic + Mystery Present)
        in_magic = include_events and (t >= 360.0) and ((t % 360.0) < 90.0)
        magic_cash_mult = 2.0 if in_magic else 1.0

        if include_events and t >= last_mystery_t:
            last_mystery_t += 240.0
            mystery_speed_end = max(t, mystery_speed_end) + 25.0
            for p in players:
                base_val = 1.6 * (1.25 ** p["lvl"]["ToyValue"])
                p["cash"] += max(150.0, base_val * 115.0)

        in_mystery_speed = t < mystery_speed_end
        mystery_spd = 1.40 if in_mystery_speed else 1.0
        in_overdrive = t < overdrive_end

        # 1. Shared Factory Output (Belt + ToyTrain)
        fstats = shared_factory_stats(factory, golden_master, in_overdrive)
        factory_belt_gifts = fstats["belt_gps"] * dt
        factory_train_gifts = fstats["train_gps"] * dt
        total_step_gifts = factory_belt_gifts + factory_train_gifts

        # Every active player earns cash from shared factory deliveries (GameServer.luau lines 1031 & 1136)
        for p in players:
            base_val = 1.6 * (1.25 ** p["lvl"]["ToyValue"])
            p["cash"] += factory_belt_gifts * base_val * 0.85 * fstats["val_mult"] * magic_cash_mult
            p["cash"] += factory_train_gifts * base_val * 0.80 * fstats["val_mult"] * magic_cash_mult

        # 2. Manual Player Unwrapping & Purchasing
        for pidx, p in enumerate(players):
            lvl = p["lvl"]
            _, t_pow, t_rate, _ = TOOLS[p["tool"]]
            unwrap_spd = (1.0 + lvl["UnwrapSpeed"] * 0.10) * speed_pass * mystery_spd
            # GameServer minInterval cap = 0.11s -> max ~9.09 swings/s
            eff_swings_per_sec = min(9.09, t_rate * unwrap_spd)
            carry_cap = 10 + lvl["CarryCapacity"] * 6
            walk_spd = 22.0 + lvl["WalkSpeed"] * 2.2

            raw_gps = t_pow * eff_swings_per_sec
            if auto_deliver:
                eff_manual_gps = raw_gps * 0.94
            else:
                fill_time = carry_cap / max(raw_gps, 0.1)
                # Avg round trip from gift pile edge to delivery pad (~260 studs)
                trip_time = 260.0 / walk_spd
                eff_manual_gps = raw_gps * (fill_time / (fill_time + trip_time))

            step_manual = eff_manual_gps * dt
            total_step_gifts += step_manual

            base_val = 1.6 * (1.25 ** lvl["ToyValue"])
            luck_ev = expected_luck_mult(lvl["ToyLuck"], luck_pass, in_magic)
            p["cash"] += step_manual * base_val * luck_ev * magic_cash_mult

            # --- Purchasing AI (Realistic Greedy + Bottleneck-Aware + Late-Game Sinks) ---
            # Priority A: Buy next sequential tool immediately when affordable
            if p["tool"] + 1 < len(TOOLS):
                next_cost = TOOLS[p["tool"] + 1][3]
                if p["cash"] >= next_cost:
                    p["cash"] -= next_cost
                    p["tool"] += 1
                    p["tool_times"].append((p["tool"] + 1, round(t / 60.0, 1)))
                    if pct >= 60.0:
                        late_game_purchases.append((round(pct, 1), round(t / 60.0, 1), f"P{pidx+1} Tool {p['tool']+1}: {TOOLS[p['tool']][0]}", next_cost))
                    continue

            # Save for next tool if close (48% of cost)
            save_for_tool = False
            if p["tool"] + 1 < len(TOOLS):
                if p["cash"] >= TOOLS[p["tool"] + 1][3] * 0.48:
                    save_for_tool = True

            if save_for_tool:
                continue

            # Build candidate list: Personal upgrades + Shared Factory upgrades
            candidates = []

            # Personal candidates
            for k in PERSONAL_UPGRADES:
                if auto_deliver and k in ("CarryCapacity", "WalkSpeed") and lvl[k] >= 3:
                    continue
                c = personal_cost(k, lvl[k])
                if c <= p["cash"]:
                    # Slight weight favoring ToyValue and UnwrapSpeed
                    weight = 0.85 if k in ("ToyValue", "UnwrapSpeed") else 1.0
                    candidates.append((c * weight, "personal", k, c))

            # Factory candidates (Respecting RequiresBelt & PlateUp bottleneck!)
            belt_lv = factory["ConveyorBelt"]
            cur_f = shared_factory_stats(factory, golden_master, False)

            for k, (_, _, _, req_belt) in FACTORY_MODULES.items():
                if req_belt and belt_lv <= 0:
                    continue
                c = factory_cost(k, factory[k])
                if c <= p["cash"]:
                    weight = 1.0
                    # If belt exists with 0 unwrappers, urgently buy ElfWorkbenches!
                    if belt_lv > 0 and cur_f["unwrap_cap"] <= 0 and k == "ElfWorkbenches":
                        weight = 0.1
                    # Bottleneck awareness: if feeder > unwrap_cap, prioritize unwrap modules; else feeder/belt
                    elif k in ("ElfWorkbenches", "RibbonSlicer") and cur_f["feeder_rate"] > cur_f["unwrap_cap"] * 1.1:
                        weight = 0.55
                    elif k in ("GiftFeeder", "ConveyorBelt") and cur_f["unwrap_cap"] > cur_f["feeder_rate"] * 1.1:
                        weight = 0.55
                    elif k == "ToyTrain":
                        weight = 0.60  # High priority late-game powerhouse
                    elif k in ("GoldenPolisher", "StarlightArch"):
                        weight = 0.70  # High priority value multipliers
                    candidates.append((c * weight, "factory", k, c))

            # Overdrive candidate (only when factory GPS >= 25, not already active, and cheaper than next major factory upgrade)
            if not in_overdrive and (cur_f["belt_gps"] + cur_f["train_gps"]) >= 25.0:
                od_c = overdrive_cost(overdrive_uses, lvl["ToyValue"])
                if od_c <= p["cash"]:
                    # Trigger overdrive when affordable and meaningfully cheap compared to remaining big upgrades
                    candidates.append((od_c * 1.15, "overdrive", "Overdrive", od_c))

            if candidates:
                candidates.sort(key=lambda x: x[0])
                _, kind, key, actual_c = candidates[0]
                p["cash"] -= actual_c
                if kind == "personal":
                    lvl[key] += 1
                    if pct >= 60.0:
                        late_game_purchases.append((round(pct, 1), round(t / 60.0, 1), f"P{pidx+1} {key} Lv.{lvl[key]}", actual_c))
                elif kind == "factory":
                    factory[key] += 1
                    if pct >= 60.0:
                        late_game_purchases.append((round(pct, 1), round(t / 60.0, 1), f"Factory {key} Lv.{factory[key]}", actual_c))
                elif kind == "overdrive":
                    overdrive_uses += 1
                    overdrive_end = max(t, overdrive_end) + OVERDRIVE_DURATION
                    if pct >= 60.0:
                        late_game_purchases.append((round(pct, 1), round(t / 60.0, 1), f"Overdrive #{overdrive_uses}", actual_c))

        gifts_left -= total_step_gifts

    hrs = t / 3600.0
    p0 = players[0]
    end_fstats = shared_factory_stats(factory, golden_master, False)
    return {
        "hrs": hrs,
        "final_tool": p0["tool"] + 1,
        "tool_times": p0["tool_times"],
        "p0_lvl": p0["lvl"],
        "p0_cash_left": p0["cash"],
        "factory": factory,
        "overdrive_uses": overdrive_uses,
        "end_fstats": end_fstats,
        "milestones": milestones_hit,
        "late_sinks": late_game_purchases,
    }


def print_report(include_events=True):
    tag = "WITH Magic/Mystery Events" if include_events else "NO Events (Pure Baseline)"
    print(f"=== UNWRAP 1,000,000 GIFTS v3.0 SIMULATION ({tag}) ===")
    for label, n, p2 in [
        ("1P Free  ", 1, False),
        ("2P Free  ", 2, False),
        ("4P Free  ", 4, False),
        ("1P P2Skip", 1, True),
    ]:
        r = simulate(n, p2, include_events=include_events)
        t_str = ", ".join([f"T{tier}@{m}m" for tier, m in r["tool_times"]])
        print(f"\n{label}: {r['hrs']:.2f} hrs ({r['hrs']*60:.1f} min) | Final Tool: T{r['final_tool']} ({TOOLS[r['final_tool']-1][0]})")
        print(f"   Tool Unlocks : {t_str}")
        print(f"   Personal Lvls: {r['p0_lvl']}")
        print(f"   Factory Lvls : {r['factory']} | Overdrive Uses: {r['overdrive_uses']}")
        fs = r["end_fstats"]
        print(f"   End Factory  : Belt={fs['belt_gps']:.1f} GPS (feed={fs['feeder_rate']:.1f}/cap={fs['unwrap_cap']:.1f}), Train={fs['train_gps']:.1f} GPS, ValMult={fs['val_mult']:.2f}x | P1 Cash Left=${r['p0_cash_left']:,.0f}")
        print(f"   60%->100% Sinks ({len(r['late_sinks'])} buys):")
        major = [x for x in r["late_sinks"] if any(k in x[2] for k in ("Tool", "ToyTrain", "StarlightArch", "GoldenPolisher", "Overdrive", "ConveyorBelt"))]
        for pct, mn, desc, cost in major[:12]:
            print(f"      [{pct:4.1f}% @ {mn:5.1f}m] {desc} (${cost:,.0f})")
        if len(major) > 12:
            print(f"      ... (+{len(major)-12} more major late-game buys)")


if __name__ == "__main__":
    print_report(include_events=True)
    print()
    print_report(include_events=False)
