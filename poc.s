; PoC: jump into and out of a runtime-written RWX block (no libc)
; build: nasm -f elf64 poc.s -o poc.o && ld poc.o -o poc

global _start

section .text

_start:
    ; mmap(NULL, 4096, RWX, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0)
    mov eax, 9
    xor edi, edi
    mov esi, 4096
    mov edx, 7              ; PROT_READ|PROT_WRITE|PROT_EXEC
    mov r10d, 0x22          ; MAP_PRIVATE|MAP_ANONYMOUS
    mov r8, -1
    xor r9d, r9d
    syscall
    cmp rax, -4095          ; kernel error range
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
    mov eax, 60
    xor edi, edi
    syscall

fail:
    mov eax, 60
    mov edi, 1
    syscall

; ---- template (position-independent) ----
stub_start:
    mov eax, 1
    mov edi, 1
    lea rsi, [rel msg]
    mov edx, msg_end - msg
    syscall
    jmp rbx
msg: db "OK", 10
msg_end:
stub_end:
