# forthasm

A proof of concept for a Forth that runs on Linux x86_64 and uses the
direct-threaded model.

## Question

Can a program allocate a writable memory block and jump into it and back out?

## Answer

Yes. `poc.s` allocates an RWX block with `mmap`, copies a stub into it at
runtime, jumps in, and jumps back out. The stub prints `OK` and the program
exits with code 0.

Checked on x86_64 Linux 7.0 (Ubuntu-style kernel), with NASM and GNU `ld`.

## Run

```
make test    # builds and runs ./poc, expects "OK" and exit code 0
make clean
```

Requires `nasm` and `ld`. There is no libc.

## How it works

- **Allocation:** `mmap(NULL, 4096, PROT_READ|PROT_WRITE|PROT_EXEC,
  MAP_PRIVATE|MAP_ANONYMOUS, -1, 0)`. If it fails, the program exits with
  code 1.
- **Writing:** the stub is assembled as a position-independent template in
  `.text`, between `stub_start` and `stub_end`. It is copied into the block
  with `rep movsb`.
- **Jumping in:** the loader puts the return address in `rbx` and does
  `jmp` to the block.
- **Jumping out:** the stub ends with `jmp rbx`. There is no `call` or
  `ret`, so no call stack is used. This is how a direct-threaded Forth leaves
  a word.
- **Code and data together:** the stub's message sits after its code in the
  block. The stub finds it with `lea rsi, [rel msg]`, so the block holds both
  executable code and data.

## Scope

This only tests the jump in and out of a runtime-written block. The mini
inner interpreter (`NEXT`, `DOCOL`, `EXIT`, and a hand-built thread of
addresses) is not built yet. That is the next step.
