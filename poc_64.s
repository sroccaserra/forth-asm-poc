; PoC: jump into and out of a runtime-written RWX block (no libc)
; build: nasm -f elf64 poc_64.s -o poc_64.o && ld poc_64.o -o poc_64

global _start

; ---- syscall numbers (x86_64 Linux) ----
SYS_WRITE       equ 1
SYS_MMAP        equ 9
SYS_EXIT        equ 60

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
    ; mmap(NULL, BLOCK_SIZE, PROT_RWX, MAP_PRIV_ANON, MMAP_NO_FD, MMAP_NO_OFFSET)
    mov eax, SYS_MMAP
    xor edi, edi
    mov esi, BLOCK_SIZE
    mov edx, PROT_RWX
    mov r10d, MAP_PRIV_ANON
    mov r8, MMAP_NO_FD
    mov r9d, MMAP_NO_OFFSET
    syscall
    cmp rax, MMAP_ERR_MIN
    jae fail
    mov r12, rax            ; block address

    ; copy template into block
    mov rdi, r12
    lea rsi, [rel stub_start]
    mov ecx, stub_end - stub_start
    rep movsb

    ; jump in; stub jumps back to rbx
    lea rbx, [rel back]
    jmp r12

back:
    mov eax, SYS_EXIT
    mov edi, EXIT_OK
    syscall

fail:
    mov eax, SYS_EXIT
    mov edi, EXIT_FAIL
    syscall

; ---- template (position-independent) ----
stub_start:
    mov eax, SYS_WRITE
    mov edi, STDOUT
    lea rsi, [rel msg]
    mov edx, msg_size
    syscall
    jmp rbx
msg: db "OK", 10
msg_size equ $ - msg
stub_end:
