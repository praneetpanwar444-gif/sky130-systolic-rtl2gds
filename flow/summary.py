"""Collect the numbers that matter from one run into a short report."""
import os, re, sys
from pathlib import Path

b = Path(sys.argv[1]); r = b / 'reports'

def text(p): p = Path(p); return p.read_text(errors='ignore') if p.exists() else ''
def last(pat, src, default='not found'):
    m = re.findall(pat, src, re.M)
    return m[-1] if m else default
def row(name, value): print(f'{name:<26}{value}')

log = text(b / 'all.log'); skew = text(r / 'clock_skew.rpt'); drv = text(r / 'drv.rpt')
wns, whs, tns = last(r'^SNAP signoff wns_setup=(\S+) wns_hold=(\S+) tns=(\S+)', log)
T = float(os.environ['CLK_PERIOD'])
row('Clock', f'{T:g} ns ({1000/T:.0f} MHz), typical corner')
row('Worst setup slack', f'{wns} ns')
row('Worst hold slack', f'{whs} ns')
row('Total negative slack', f'{tns} ns')
src, tgt = last(r'([0-9.]+) source latency', skew, '0'), last(r'([0-9.]+) target latency', skew, '0')
row('Clock skew', f'{abs(float(src)-float(tgt)):.2f} ns between the worst pair (uncertainty not included)')
row('Cell area after synthesis', last(r'Chip area.*: ([0-9.]+)', text(b / 'synth_stat.txt')) + ' um2')
row('Design area', last(r'^Design area (.+)$', log))
row('Placed instances', last(r'^CELLS (\d+)', log) + ' (with taps and fillers)')
p = re.findall(r'^Total\s+\S+\s+\S+\s+\S+\s+(\S+)', text(r / 'power.rpt'), re.M)
row('Power', f'{float(p[-1])*1000:.1f} mW (default activity)' if p else 'not found')
row('Worst IR drop on VDD', last(r'[Ww]orst(?:case)? IR drop\s*:\s*(\S+)', log) + ' V')
row('Routed wire length', last(r'otal wire length = (\d+)', log) + ' um')
row('Router violations', last(r'Completing 100% with (\d+) violations', log))
row('Antenna violations', last(r'Found (\d+) net violations', log))
row('Slew and cap violations', drv.count('VIOLATED'))
row('KLayout DRC violations', last(r'Total violations: (\d+)', text(b / 'drc.log')))
row('LVS', 'match' if "Netlists match" in text(b / 'lvs.log') else 'NOT MATCHED')
row('RTL simulation', last(r'^((?:PASS|FAIL).*)$', text(r / 'sim_rtl.txt')))
row('Routed netlist simulation', last(r'^((?:PASS|FAIL).*)$', text(r / 'sim_gate.txt')))
