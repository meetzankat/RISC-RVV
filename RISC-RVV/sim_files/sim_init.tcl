# Auto-load memory files into simulation
proc load_memories {} {
    set imem_file {E:/Vivado/risc_04/risc_04.sim/sim_1/behav/xsim/imem.mem}
    set dmem_file {E:/Vivado/risc_04/risc_04.sim/sim_1/behav/xsim/dmem.mem}

    # Load imem
    set f [open $imem_file r]
    set idx 0
    while {[gets $f line] >= 0} {
        set line [string trim $line]
        if {$line ne "" && ![string match "@*" $line]} {
            set_value -radix hex  "/tb_nexys_top/dut/u_cpu/u_imem/mem\[$idx\]"  $line
            incr idx
            if {$idx >= 1024} break
        }
    }
    close $f
    puts "imem loaded: $idx words"

    # Load dmem
    set f [open $dmem_file r]
    set idx 0
    while {[gets $f line] >= 0} {
        set line [string trim $line]
        if {$line ne "" && ![string match "@*" $line]} {
            set_value -radix hex  "/tb_nexys_top/dut/u_cpu/u_dmem/mem\[$idx\]"  $line
            incr idx
            if {$idx >= 2048} break
        }
    }
    close $f
    puts "dmem loaded: $idx words"
    puts "Memory load complete"
}

load_memories
run 500ms
