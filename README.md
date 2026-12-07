# forthasm

A proof of concept for a Forth that runs on Linux (x86_64 and 32-bit x86) and
uses the direct-threaded model.

## Question

Can a program allocate a writable memory block and jump into it and back out?

## Answer

Yes. `poc_64.s` (x86_64) and `poc_32.s` (32-bit x86) each allocate an RWX
block with `mmap`, copy a stub into it at runtime, jump in, and jump back out.
The stub prints `OK` and the program exits with code 0.

Checked on x86_64 Linux 7.0 (Ubuntu-style kernel), with NASM and GNU `ld`.
The 32-bit version runs as a 32-bit binary on the same 64-bit kernel.

## Run

```
make test     # builds and runs both versions, expects "OK" and exit code 0
make test_64  # 64-bit only (poc_64.s)
make test_32  # 32-bit only (poc_32.s, int 0x80)
make clean
```

Requires `nasm` and `ld`. There is no libc.

## How it works (64-bit)

- **Allocation:** `mmap(NULL, 4096, PROT_READ|PROT_WRITE|PROT_EXEC,
  MAP_PRIVATE|MAP_ANONYMOUS, -1, 0)`. If it fails, the program exits with
  code 1.
- **Writing:** the stub is assembled as a position-independent template in
  `.text`, between `stub_start` and `stub_end`. It is copied into the block
  with `rep movsb`.
- **Jumping in:** the loader puts the return address in `rbx` and does
  `jmp` to the block.
- **Jumping out:** the stub ends with `jmp rbx`. There is no `call` or
  `ret`, so no call stack is used (the 32-bit stub uses `call` once, see
  below). This is how a direct-threaded Forth leaves
  a word.
- **Code and data together:** the stub's message sits after its code in the
  block. The stub finds it with `lea rsi, [rel msg]`, so the block holds both
  executable code and data.

## 32-bit version (`poc_32.s`)

It follows the same steps as the 64-bit version. These parts differ:

- **System calls:** it uses `int 0x80` with the i386 numbers (`exit` = 1,
  `write` = 4, `mmap2` = 192), not `syscall`. Arguments go in `ebx`, `ecx`,
  `edx`, `esi`, `edi`, `ebp`.
- **Allocation:** it calls `mmap2`, whose offset is counted in 4096-byte pages
  (here 0). The old `mmap` (90) takes a pointer to an argument struct instead.
- **Return address:** it is kept in `ebp`, because `int 0x80` preserves every
  register except `eax`. The stub ends with `jmp ebp`.
- **Finding the data:** 32-bit x86 has no RIP-relative addressing, so the stub
  gets its own address with `call` / `pop ecx`, then adds `msg - stub_here`.
  This replaces `lea rsi, [rel msg]`. The `call` pushes a return address that
  the `pop` removes right away, so the stack is balanced.
- **Absolute addresses:** the loader copies the stub with `mov esi,
  stub_start`. This is fine for a static, non-PIE binary.
- **Linking:** `ld -m elf_i386`, with `nasm -f elf32`.

## Scope

This only tests the jump in and out of a runtime-written block. The mini
inner interpreter (`NEXT`, `DOCOL`, `EXIT`, and a hand-built thread of
addresses) is not built yet. That is the next step.
