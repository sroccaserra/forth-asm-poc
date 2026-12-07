; PoC: jump into and out of a runtime-written RWX block (no libc), 32-bit
; build: nasm -f elf32 poc_32.s -o poc_32.o && ld -m elf_i386 poc_32.o -o poc_32

bits 32
global _start

; ---- syscall numbers (i386 Linux, int 0x80) ----
SYS_EXIT        equ 1
SYS_WRITE       equ 4
SYS_MMAP2       equ 192         ; offset is in 4096-byte pages

; ---- mmap protection / flags ----
PROT_READ       equ 0x1
PROT_WRITE      equ 0x2
PROT_EXEC       equ 0x4
PROT_RWX        equ PROT_READ | PROT_WRITE | PROT_EXEC
MAP_PRIVATE     equ 0x02
MAP_ANONYMOUS   equ 0x20
MAP_PRIV_ANON   equ MAP_PRIVATE | MAP_ANONYMOUS
MMAP_ERR_MIN    equ -4095       ; return values >= this (unsigned) are -errno

; ---- file descriptors ----
STDOUT          equ 1
MMAP_NO_FD      equ -1          ; anonymous mapping: no backing file
MMAP_NO_OFFSET  equ 0

; ---- sizes / exit codes ----
BLOCK_SIZE      equ 4096
EXIT_OK         equ 0
EXIT_FAIL       equ 1

section .text

_start:
    ; mmap2(NULL, BLOCK_SIZE, PROT_RWX, MAP_PRIV_ANON, MMAP_NO_FD, MMAP_NO_OFFSET)
    ; args: ebx, ecx, edx, esi, edi, ebp
    mov eax, SYS_MMAP2
    xor ebx, ebx
    mov ecx, BLOCK_SIZE
    mov edx, PROT_RWX
    mov esi, MAP_PRIV_ANON
    mov edi, MMAP_NO_FD
    mov ebp, MMAP_NO_OFFSET
    int 0x80
    cmp eax, MMAP_ERR_MIN
    jae fail
    mov ebx, eax            ; block address

    ; copy template into block
    mov edi, ebx
    mov esi, stub_start
    mov ecx, stub_end - stub_start
    rep movsb

    ; jump in; stub jumps back to ebp (int 0x80 preserves it)
    mov ebp, back
    jmp ebx

back:
    mov eax, SYS_EXIT
    mov ebx, EXIT_OK
    int 0x80

fail:
    mov eax, SYS_EXIT
    mov ebx, EXIT_FAIL
    int 0x80

; ---- template (position-independent) ----
; no RIP-relative addressing in 32-bit: get our own address via call/pop
stub_start:
    call stub_here
stub_here:
    pop ecx
    add ecx, msg - stub_here    ; ecx = address of msg in the copy
    mov eax, SYS_WRITE
    mov ebx, STDOUT
    mov edx, msg_size
    int 0x80
    jmp ebp
msg: db "OK", 10
msg_size equ $ - msg
stub_end:
