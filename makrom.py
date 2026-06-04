#!/usr/bin/env python3
"""
makrom.py -- firmware.hex -> firmware_init.vh
Generates Verilog initial block for RAM, replacing $readmemh.
Yosys maps this to BRAM init values correctly.

Usage: python makrom.py firmware.hex 8192 > firmware_init.vh
"""
import sys

def main():
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <firmware.hex> <num_words>", file=sys.stderr)
        sys.exit(1)

    hex_file  = sys.argv[1]
    num_words = int(sys.argv[2])

    words = []
    with open(hex_file) as f:
        for line in f:
            line = line.strip()
            if line:
                words.append(int(line, 16))

    while len(words) < num_words:
        words.append(0)
    words = words[:num_words]

    print("// Auto-generated from firmware.hex - do not edit")
    print("initial begin")
    for i, w in enumerate(words):
        if w != 0:
            print(f"    ram[{i}] = 32'h{w:08X};")
    print("end")

if __name__ == "__main__":
    main()
