#!/bin/bash
# ═══ 2COOL HVAC BOT FIX — Feb 16, 2026 ═══
# Fixes wrong commission structure across all files
# Run on VPS: bash /tmp/hvac_fix.sh

set -e
echo "═══ 2COOL HVAC BOT FIX ═══"
echo ""

# ── Step 1: Backup everything ──
echo "1/5 Backing up current files..."
BACKUP="/home/ismael/clawd-hvac/backups/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP"
cp /home/ismael/clawd-hvac/CLAUDE.md "$BACKUP/"
cp /home/ismael/clawd-hvac/scripts/commission_calc.py "$BACKUP/"
cp /home/ismael/clawd-hvac/companies/2cool/budget_config.json "$BACKUP/"
cp /home/ismael/clawd-hvac/scripts/daily_brief.py "$BACKUP/"
echo "   Backed up to $BACKUP"

# ── Step 2: Deploy fixed CLAUDE.md ──
echo "2/5 Deploying fixed CLAUDE.md..."
wget -q -O /home/ismael/clawd-hvac/CLAUDE.md "https://raw.githubusercontent.com/ismaelsoto120/openclaw-deploy/refs/heads/main/CLAUDE.md" 2>/dev/null || {
    echo "   GitHub not available, using local copy..."
    cp /tmp/CLAUDE.md /home/ismael/clawd-hvac/CLAUDE.md
}
echo "   ✅ CLAUDE.md updated"

# ── Step 3: Deploy fixed commission_calc.py ──
echo "3/5 Deploying fixed commission_calc.py..."
wget -q -O /home/ismael/clawd-hvac/scripts/commission_calc.py "https://raw.githubusercontent.com/ismaelsoto120/openclaw-deploy/refs/heads/main/commission_calc.py" 2>/dev/null || {
    echo "   GitHub not available, using local copy..."
    cp /tmp/commission_calc.py /home/ismael/clawd-hvac/scripts/commission_calc.py
}
echo "   ✅ commission_calc.py updated"

# ── Step 4: Fix budget_config.json commission section ──
echo "4/5 Fixing budget_config.json commission structure..."
python3 << 'PYFIX'
import json

path = "/home/ismael/clawd-hvac/companies/2cool/budget_config.json"
with open(path) as f:
    config = json.load(f)

# Fix the commission section with CONFIRMED numbers
config["commission"] = {
    "salary": 100000,
    "target_bonus_annual": 27212,
    "monthly_target": 2268,
    "kpi1": "Gross Margin %",
    "kpi2": "Revenue",
    "kpi1_weight": 0.50,
    "kpi2_weight": 0.50,
    "floor_pct": 80,
    "ceiling_pct": 200,
    "floor_type": "HARD_PER_KPI",
    "max_monthly": 4536,
    "max_annual": 54424,
    "status": "CONFIRMED",
    "confirmed_by": "COO Carey - 2Cool GM Bonus Worksheet",
    "validated": "Jan 2026 = $1,260 payout matches exactly",
    "NOTE": "KPI2 is REVENUE not Net Income. 80% is HARD floor not soft."
}

# Also fix gm_target_pct entries per month
config["gm_target_pct"] = 50  # default

with open(path, "w") as f:
    json.dump(config, f, indent=2)

print("   ✅ budget_config.json commission section fixed")
PYFIX

# ── Step 5: Fix daily_brief.py footer and commission references ──
echo "5/5 Patching daily_brief.py..."
python3 << 'PYFIX2'
import re

path = "/home/ismael/clawd-hvac/scripts/daily_brief.py"
with open(path) as f:
    content = f.read()

# Fix the footer - remove "PENDING" language
content = content.replace(
    'Commission structure PENDING confirmation.',
    'Commission: $100K salary + $2,268/mo bonus. KPI1=GM% KPI2=Revenue. 80% hard floor per KPI.'
)

# Fix compute_commission to use the real formula
# Find and replace the compute_commission function
old_sig = 'def compute_commission(gm_achievement, ni_achievement, config):'
if old_sig in content:
    # Replace the entire function
    start = content.index(old_sig)
    # Find the next function definition
    next_func = content.index('\ndef ', start + 1)
    
    new_func = '''def compute_commission(gm_achievement, ni_achievement, config):
    """Compute commission — CONFIRMED FORMULA from Carey's worksheet."""
    # NOTE: ni_achievement is actually REVENUE achievement now
    # The daily_brief calls this with revenue achievement as the second arg
    comm = config["commission"]
    monthly_target = comm.get("monthly_target", 2268)
    floor = comm.get("floor_pct", 80)
    ceiling = comm.get("ceiling_pct", 200)

    # 80% HARD floor per KPI
    kpi1_pay = min(ceiling, gm_achievement) if gm_achievement >= floor else 0
    kpi2_pay = min(ceiling, ni_achievement) if ni_achievement >= floor else 0

    # 50/50 weighted
    weighted = min(ceiling, kpi1_pay * 0.5 + kpi2_pay * 0.5)

    # Payout
    payout = round(monthly_target * (weighted / 100))

    if kpi1_pay == 0 and kpi2_pay == 0:
        status = "BOTH KPIs BELOW 80% FLOOR"
    elif kpi1_pay == 0:
        status = f"GM% below 80% floor (${0}), Revenue {ni_achievement:.0f}%"
    elif kpi2_pay == 0:
        status = f"GM% {gm_achievement:.0f}%, Revenue below 80% floor (${0})"
    else:
        status = f"{weighted:.1f}% weighted"

    return payout, status

'''
    content = content[:start] + new_func + content[next_func:]

with open(path, "w") as f:
    f.write(content)

print("   ✅ daily_brief.py patched")
PYFIX2

echo ""
echo "═══ ALL FIXES APPLIED ═══"
echo ""
echo "Summary of changes:"
echo "  ✅ CLAUDE.md — Correct commission ($2,268/mo, GM%+Revenue, 80% hard floor)"
echo "  ✅ commission_calc.py — New formula (was 2% of rev, now $2,268 × weighted%)"
echo "  ✅ budget_config.json — Commission section updated to CONFIRMED"
echo "  ✅ daily_brief.py — Footer fixed, commission function patched"
echo ""
echo "Test with: python3 /home/ismael/clawd-hvac/scripts/commission_calc.py --gm_actual 37 --gm_target 50 --rev_actual 104498 --rev_target 94013"
echo "Expected: \$1,260 (matches January actual)"
echo ""
echo "Backups at: $BACKUP"
