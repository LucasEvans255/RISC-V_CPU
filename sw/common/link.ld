ENTRY(_start)

MEMORY {
  IMEM (rx) : ORIGIN = 0x00000000, LENGTH = 32K
  DMEM (rwx) : ORIGIN = 0x00008000, LENGTH = 32K
}

SECTIONS {
  /* Grabs .sections .text.init first and places it under _start as _start lives at 0x0
    * Then grabs remaining .text and .text.<func> sections from .o files and places them under text.init
    * */
  .text : {
    *(.text.init)
    *(.text*)
  } > IMEM
  
  .rodata : { *(.rodata*) } > DMEM
  .data  : { *(.data*) } > DMEM
  
  /* Use current counter to create bss segment */
  .bss : {
    _bss_start = .;
    *(.bss*)
    _bss_end = .;
  } > DMEM

  _stack_top = ORIGIN(DMEM) + LENGTH(DMEM);
}
