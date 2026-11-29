.macro write addr, val
    li t0, \val
    li t1, \addr
    sw t0, (t1)
.endm

.macro writer addr, reg
    li t0, \addr
    sw \reg, (t0)
.endm

.macro read addr, reg
    li t0, \addr
    lw \reg, (t0)
.endm

.macro set mask, reg
    li t0, \mask
    or \reg, \reg, t0 
.endm

.macro clear mask, reg
    li t0, ~(\mask)
    and \reg, \reg, t0 
.endm

.macro led
//turn on the blue led on the pinecone
    write 0x40000114, 0xB000000
    write 0x40000190, 1<<11
.endm

.macro cease
//halt the cpu (custom hcf (halt and catch fire) instruction from sifive)
    .word 0x30500073
.endm

//register bases
.equ global_base_address, 0x40000000
.equ DMA_base_address, 0x4000C000
//registers
.equ clk_cfg2, global_base_address + 0x8
.equ DMA_IntStatus, DMA_base_address + 0x0
.equ DMA_IntTCStatus, DMA_base_address + 0x4
.equ DMA_IntTCClear, DMA_base_address + 0x8
.equ DMA_IntErrorStatus, DMA_base_address + 0xC
.equ DMA_IntErrClr, DMA_base_address + 0x10
.equ DMA_RawIntTCStatus, DMA_base_address + 0x14
.equ DMA_RawIntErrorStatus, DMA_base_address + 0x18
.equ DMA_EnbldChns, DMA_base_address + 0x1Cl
.equ DMA_SoftBReq, DMA_base_address + 0x20
.equ DMA_SoftSReq, DMA_base_address + 0x24
.equ DMA_SoftLBReq, DMA_base_address + 0x28
.equ DMA_SoftLSReq, DMA_base_address + 0x2C
.equ DMA_Top_Config, DMA_base_address + 0x30
.equ DMA_Sync, DMA_base_address + 0x34
.equ DMA_C0SrcAddr, DMA_base_address + 0x100
.equ DMA_C0DstAddr, DMA_base_address + 0x104
.equ DMA_C0LLI, DMA_base_address + 0x108
.equ DMA_C0Control, DMA_base_address + 0x10C
.equ DMA_C0Config, DMA_base_address + 0x110

//constants
.equ MAGICCODE, 0xDEADF00D  #value we're copying
.equ endianness, 0          #little
.equ sdma_enable, 1         #enable
.equ term_cnt_int_en, 1 << 31   #disables linked list behavior
.equ prot, 0 << 28          #whatever that means
.equ dst_inc, 1 << 27       #increment destination address after each transfer
.equ src_inc, 1 << 26       #increment destination address after each transfer
.equ src_lrgr_dst, 0 << 24     # ?? "In Memory_to_memory mode, Set this bit high when Src data size is larger than Dst"
.equ dst_t_wdth, 2 << 21    #bytes per transfer (starts at 0=1, 1=2, 2=4)
.equ src_t_wdth, 2 << 18    #bytes per transfer (starts at 0=1, 1=2, 2=4)
.equ dst_brst_sze, 0 << 15  #probably amount of transfers per burst (starts at 0)
.equ src_brst_sze, 0 << 12  #probably amount of transfers per burst (starts at 0)
.equ t_sze, 1 << 0          #amount of tranfers (starts at 1)
.equ halt, 0 << 18          #not needed
.equ lock, 0 << 16          #whatever that means
.equ term_cnt_int_msk, 0 << 15  #don't care, core wont trap, cuz ints are probably disabled on the core by default
.equ int_err_msk, 0 << 14       #don't care, core wont trap, cuz ints are probably disabled on the core by default
.equ dma_direction, 0 << 11 #memory-to-memory controlled by software
.equ dst_prphrl, 0 << 6     #ignored because we copy memory to memory
.equ src_prphrl, 0 << 1     #ignored because we copy memory to memory
.equ ch0_enable, 1 << 0     #yes, enable the channel
//configuration values
.equ enable_dma_clk, 0b11111111 << 24
.equ general_dma_config, ( endianness << 1 | sdma_enable << 0 )
.equ disable_sync, 0
.equ source_address, 0x42020000
.equ destination_address, ( source_address + 0x100 )
.equ dma0_control, ( term_cnt_int_en | prot | dst_inc | src_inc | src_lrgr_dst | dst_t_wdth | src_t_wdth | dst_brst_sze | src_brst_sze | t_sze )
.equ dma0_configure_enable, ( halt | lock | term_cnt_int_msk | int_err_msk | dma_direction | dst_prphrl | src_prphrl | ch0_enable ) # = 0b1

//code
//the scope of this program is to test the dma by writing one word (MAGICCODE) to a location in memory,
//telling the DMA channel0 to copy it to a second location,
//waiting for the transfer to complete, checking whether the word has been copied successfully, and setting pin 11 low (light up blue led), if so
.section .text
.globl _start
.globl main
_start:
main:
//enable DMA clock
    read clk_cfg2, t1
    li t0, enable_dma_clk
    or t1, t0, t1
    writer clk_cfg2, t1
//provision initial data
    write source_address, MAGICCODE
//copy data with DMA from 0x42020000 to 0x42020100
    //enable s(oftware?)DMA and set endianness to litte
        write DMA_Top_Config, general_dma_config
    //disable sync
        write DMA_Sync, disable_sync
    //configure DMA channel0 source & destination
        write DMA_C0SrcAddr, source_address
        write DMA_C0DstAddr, destination_address
    //configure channel0 settings
        write DMA_C0Control, dma0_control
        write DMA_C0Config, dma0_configure_enable
//wait a while for transfer to complete
    delay:
            li t0, 100
        loop:
            addi t0, t0, -1
            blt zero, t0, loop
//check final data
    read destination_address, t0
    li t1, MAGICCODE
    xor t0, t0, t1
    bnez t0, cease
    led
    cease: cease
/*notes:
    Why does the dma_clk_en field in register clk_cfg2 have 8 bits? "CH0, 1, 2, AHBm, AHBs, Rqs" That's only 5 bits! What about the other? What about channel3?
    What does prot in DMA_C0Control, and lock in DMA_C0Config do?
    Why are transfer width fields DWidth, and SWidth 3 bits wide?
        Are values >2 rounded down to 2, meaning 4 bytes is the maximum?
        Is the highest width setting DWidth=2(4 bytes), or is it higher, thus justifying the 3 bit field?
    What is SLargerD for? Do you have to set it in memory-to-memory mode when the source transfer width is larger than the destination one, so it can meet timing reqirements?
*/
