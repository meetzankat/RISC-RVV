📄 **[Read the full project report](https://docs.google.com/document/d/13WGg8GyftbWtEWgkR47qhOn9tOPw5KScFVIbqqitPjQ/edit?usp=sharing)**

# RISC-RVV: RISC-V Vector Extension for AI

Project developed as part of research and implementation of the **RISC-V Vector Extension (RVV)** for AI acceleration.

A custom implementation of the **RISC-V Vector Extension (RVV)** using **Verilog HDL**. This project extends a scalar RISC-V processor with vector processing capabilities to accelerate AI and data-parallel workloads.

The design introduces a **Vector Control Unit (VCU)**, **Vector ALU (VALU)**, **Vector Registers**, and vector memory operations while maintaining compatibility with the RISC-V architecture.

---

## Project Overview

Artificial Intelligence, Machine Learning, and scientific computing rely heavily on vector and matrix operations. Traditional scalar processors execute one element per instruction, resulting in lower throughput for data-parallel workloads.

The RISC-V Vector Extension (RVV) solves this problem by introducing vector instructions capable of processing multiple data elements simultaneously.

This project demonstrates a simplified RVV implementation with limited vector instructions, designed and simulated in **Verilog HDL** using **Xilinx Vivado**.

---

## Features

- RV32I-based RISC-V processor
- Custom Vector Extension (RVV)
- Vector Control Unit (VCU)
- Vector ALU (VALU)
- Vector Register File
- Vector Load/Store support
- Matrix-Vector multiplication example
- Vivado simulation
- FPGA implementation
- Resource utilization report
- Power analysis

---

# Architecture

```
                   +-----------------+
                   | Program Counter |
                   +--------+--------+
                            |
                            v
                  +--------------------+
                  | Instruction Memory |
                  +--------+-----------+
                           |
                           v
                  +--------------------+
                  | Instruction Decode |
                  +--------+-----------+
                           |
              +-------------------------+
              | Scalar & Vector Control |
              +-------------------------+
                           |
          +----------------+----------------+
          |                                 |
          | Scalar                          | Vector
          |                                 |
          v                                 v
     +-----------+                 +------------------+
     | Registers |                 | Vector Registers |
     +-----+-----+                 +-------+----------+
           |                               |
           |                               |
           |                               |                   
           v                               v                   
     +------------+                  +------------+
     | scalar ALU |                  | Vector ALU |
     +------------+                  +------------+
            |                              |           
            |                              |
            +---------+----------+---------+
                           |
                           v 
                    +-------------+  
                    | Data Memory |
                    +-------------+  
```           

--- 

# Vector Configuration

| Parameter | Value |
|-----------|-------|
| Vector Length (VLEN) | 128 bits |
| Element Width (SEW) | 32 bits |
| Elements per Vector | 4 |

---

# Execution Flow

### 1. Instruction Fetch

The processor fetches instructions using the Program Counter.

### 2. Instruction Decode

Instructions are classified as:

- Scalar instructions
- Vector instructions

Vector instructions are forwarded to the Vector Control Unit.

### 3. Vector Control Unit

The VCU configures vector execution by reading:

- Vector Length (vl)
- Vector Type (vtype)

---

### 4. Vector Load

The Vector Load/Store Unit (VLSU):

- Reads vector data from memory
- Packs elements into vector registers

---

### 5. Vector Execution

The VALU executes vector arithmetic in parallel using multiple execution lanes.

Operations include:

- Vector Add
- Vector Multiply
- Vector Accumulate
- Logical operations

---

### 6. Vector Store

The processed vector is written back to memory through the VLSU.

---

# Vector Hardware

The design introduces additional hardware compared to a scalar processor:

- Vector Registers
- Vector ALU
- Vector Control Unit
- Vector Load/Store Unit

The VALU contains **four parallel 32-bit execution lanes**, allowing simultaneous processing of four vector elements.

---

# Example: Matrix-Vector Multiplication

The demo program computes

```
Y = A × X
```

where

```
A =
1   2   3   4
5   6   7   8
9  10  11  12
13 14  15  16

X =
1
2
3
4
```

Result:

```
Y =
30
70
110
150
```

---

# Simulation Results

Simulation executed successfully.

```
Result Register = 30

Y[0] = 30
Y[1] = 70
Y[2] = 110
Y[3] = 150

MATVEC PASS
```

---

# Repository Structure

```
RISC-RVV/

├── source_files/
│   ├── CPU
│   ├── Vector Control
│   ├── Vector ALU
│   ├── Vector Registers
│   └── Other RTL modules
│
├── sim_files/
│   ├── Testbench
│   └── Simulation scripts
│
├── user_files/
│   └── mem_init_files/
│
├── RISCV_RV32I_RVV_ISA_Manual.pdf
│
└── README.md
```

---

# Vivado Implementation

The project is implemented using:

- Xilinx Vivado
- Verilog HDL
- Artix-7 FPGA
- RV32I Processor
- Custom RVV Extension

---

# FPGA Resource Utilization

The design occupies only a small portion of the FPGA resources.

Highlights:

- Slice LUTs
- Registers
- Block RAM
- DSP Blocks
- Clock Buffers

This leaves significant room for future RVV enhancements.

---

# Power Analysis

Power estimation includes:

- Dynamic Power
- Static Power
- Logic
- BRAM
- DSP
- Clock Network

The implementation demonstrates relatively low overall power consumption.

---

# Future Improvements

- Complete RVV ISA support
- Floating-point vector instructions
- Vector Multiply-Accumulate
- Vector Reduction
- Mask operations
- Vector Gather/Scatter
- AI acceleration instructions
- SIMD optimization

---

# Tools Used

- Verilog HDL
- Xilinx Vivado
- RV32I ISA
- RISC-V Vector Extension (RVV)
- FPGA (Artix-7)
- TCL Simulation

---

# Applications

- Artificial Intelligence
- Machine Learning
- Computer Vision
- Signal Processing
- Scientific Computing
- Matrix Operations
- High-Performance Computing

---
