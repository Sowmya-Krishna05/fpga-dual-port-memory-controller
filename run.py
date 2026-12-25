#!/usr/bin/env python3
"""Portable RTL simulation runner. Python standard library only."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
CONFIGS = [(4, 16), (3, 8)]

def cmd(name):
    value=os.environ.get(name.upper(), name)
    result=shutil.which(value)
    if not result:
        raise SystemExit(f"{name} not found. Install it and put it on PATH (or set {name.upper()}).")
    return result

def run():
    ap=argparse.ArgumentParser()
    ap.add_argument("--vcd", action="store_true", help="save waveforms (optional)")
    ap.add_argument("--random-cycles", type=int, default=1500, help="random cycles per configuration (minimum 1)")
    args=ap.parse_args()
    if args.random_cycles<1:
        ap.error("random cycles must be >=1")
    iverilog=cmd("iverilog")
    vvp=cmd("vvp")
    build=ROOT/"build"
    build.mkdir(exist_ok=True)
    logs=[]
    for aw,dw in CONFIGS:
        folder=build/f"a{aw}_d{dw}"
        folder.mkdir(exist_ok=True)
        exe=folder/"sim.vvp"
        argv=[iverilog,"-g2012","-Wall","-s","tb_dual_port_mem_ctrl",
              f"-Ptb_dual_port_mem_ctrl.ADDR_WIDTH={aw}",
              f"-Ptb_dual_port_mem_ctrl.DATA_WIDTH={dw}",
              f"-Ptb_dual_port_mem_ctrl.RANDOM_CYCLES={args.random_cycles}",
              "-o",str(exe),str(ROOT/"dual_port_mem_ctrl.sv"),
              str(ROOT/"tb_dual_port_mem_ctrl.sv")]
        compiled=subprocess.run(argv, cwd=folder, text=True, capture_output=True)
        if compiled.returncode:
            print(compiled.stdout+compiled.stderr, file=sys.stderr); return compiled.returncode
        print(f"--- {aw}-bit address / {dw}-bit word ---")
        result=subprocess.run([vvp,str(exe)]+(["+vcd"] if args.vcd else []),
                              cwd=folder,text=True,capture_output=True)
        output=result.stdout+result.stderr
        print(output,end="")
        (folder/"simulation.log").write_text(compiled.stdout+compiled.stderr+output)
        if result.returncode or "PASS: all" not in output:
            return result.returncode or 1
        logs.append(output)
    (build/"simulation_summary.log").write_text("".join(logs))
    print("PASS: both parameter configurations")
    return 0

if __name__=="__main__":
    sys.exit(run())
