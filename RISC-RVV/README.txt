# RISC-V Vector Extension (RVV) for AI Acceleration

📄 **[Read the full project report](https://docs.google.com/document/d/13WGg8GyftbWtEWgkR47qhOn9tOPw5KScFVIbqqitPjQ/edit?usp=sharing)**

A Verilog implementation of a RISC-V (RV32I) processor extended with a limited set of vector (RVV) instructions, targeting matrix computations used in AI workloads.

**Student:** Meet Zankat (202304029), Dhirubhai Ambani University
**Mentor:** Pankaj Kumar

## Why RVV?

AI workloads rely heavily on vector and matrix operations. A scalar core processes one data element per instruction, while a vector core processes several elements with a single instruction.

## Architecture

The vector subsystem is added alongside the scalar datapath:

- **Vector Control Unit (VCU):** reads the vector configuration (`vl`, `vtype`) and controls vector execution.
- **Vector register file:** holds source and destination vectors.
- **Vector ALU (VALU):** four parallel 32-bit lanes, with no carry between lanes.
- **Vector Load/Store Unit (VLSU):** moves vector data between memory and registers, for example with `vle32.v` and `vse32.v`.

| Parameter | Value |
|---|---|
| Vector length (VLEN) | 128 bits |
| Element width (SEW) | 32 bits |
| Elements per vector | 4 |

### Execution flow

1. Fetch the instruction using the program counter.
2. Decode it as a scalar or vector instruction.
3. Dispatch vector instructions to the VCU.
4. Load vector data through the VLSU.
5. Execute across the VALU lanes.
6. Write results back to registers or memory.

## Demo: matrix-vector multiplication

`demo.c` computes `y = A * x`:

```
A = [ 1  2  3  4 ]     x = [ 1 ]     y = [  30 ]
    [ 5  6  7  8 ]         [ 2 ]         [  70 ]
    [ 9 10 11 12 ]         [ 3 ]         [ 110 ]
    [13 14 15 16 ]         [ 4 ]         [ 150 ]
```

Simulation output (Vivado XSim):

```
Halted at cycle 564
y[0]=30 y[1]=70 y[2]=110 y[3]=150
UART: "Result: 30\r\n"
MATVEC PASS: y=[30,70,110,150]
```

## FPGA results

Target device: Artix-7 `xc7a100tcsg324-1`, Vivado 2025.1

### Resource utilization (synthesis)

| Resource | Used | Available | Utilization |
|---|---|---|---|
| Slice LUTs | 2,559 | 63,400 | 4.04% |
| Slice registers | 623 | 126,800 | 0.49% |
| Block RAM tiles | 4.5 | 135 | 3.33% |
| DSP48E1 | 9 | 240 | 3.75% |
| Bonded IOB | 20 | 210 | 9.52% |

### Power estimate (implemented netlist)

| Type | Power |
|---|---|
| Dynamic | 0.056 W |
| Device static | 0.097 W |
| **Total on-chip** | **0.154 W** |

Junction temperature: 25.7 °C. Vivado reports medium confidence for this estimate.

## Repository

- [Source files](https://github.com/meetzankat/RISC-RVV/tree/main/RISC-RVV/source_files)
- [Simulation files](https://github.com/meetzankat/RISC-RVV/tree/main/RISC-RVV/sim_files)
- [Memory initialization files](https://github.com/meetzankat/RISC-RVV/tree/main/RISC-RVV/user_files/mem_init_files)
- [RV32I + RVV ISA manual (PDF)](https://github.com/meetzankat/RISC-RVV/blob/main/RISCV_RV32I_RVV_ISA_Manual.pdf)

## How to simulate

1. Create a Vivado project for the `xc7a100tcsg324-1` device.
2. Add the source, simulation and memory initialization files.
3. Set `tb_nexys_top` as the simulation top module.
4. Run behavioral simulation and check the Tcl console for `MATVEC PASS`.
