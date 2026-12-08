# Handoff: learning to implement Forth in x86 / x86-64 assembly

Next session focus: **learn how to implement Forth in x86 or x64 assembly** (design study, then the mini inner interpreter).

## Where the code stands

Read `README.md` for what the PoC proves and how it works (RWX `mmap` block, stub copied in, `jmp` in and out, 64-bit and 32-bit versions, why not `.data`). Don't repeat it here.

- `poc_64.s`, `poc_32.s`, `Makefile` (`make test`, `test_64`, `test_32`, `clean`). Both versions print `OK`, exit 0. Verified this session.
- Committed (see `git log`): `Use msg_size instead of msg_end`, `Add 32 bit version`, `Document why use mmap over .data section`. `.gitignore` ignores `poc_64`, `poc_32` and `*.o`.
- If committing, end the message with the attribution line from the session's system reminder.
- The README's stated next step: mini inner interpreter (`NEXT`, `DOCOL`, `EXIT`, hand-built thread of addresses). Not started.

## Decisions and facts established this session

- User wants a **direct-threaded** Forth (README says so). Leaving a word is `jmp`, not `ret`; no `call`/`ret` in the inner interpreter.
- Names: `poc_64.s` / `poc_32.s` (user's choice).
- JONESFORTH is **indirect threaded** (`NEXT` = `lodsl; jmp *(%eax)`), documents direct threading as an alternative but doesn't implement it. Data stack = `%esp` (push/pop), return stack = `%ebp` by hand (8192 bytes in `.bss`). Helpers like `_KEY`/`_WORD` take args in registers, so `call`/`ret` never offsets the data stack. Verified against the source with line numbers in `docs/research/forth-in-assembly.md`.
- Data stack tradeoffs discussed: `rsp` as data stack is compact and fast but shares `rsp` with `call`, signals, overflow is silent (underflow reads `argc`/`argv`). JONESFORTH saves the initial `esp` in `S0` (jf.S:568), but only `jonesforth.f` reads it, not the assembly. A custom stack allows bounds checks and guard pages. JONESFORTH's data stack is the Linux process stack with no init or checks; that it is bounded by `ulimit -s` is my inference, not stated in its source (UNVERIFIED).
- `call` / `pop` as a get-PC idiom (used in `poc_32.s`) is **not free**: Agner Fog calls it a "Bad method!" because the unmatched `call` makes later returns mispredict on many CPUs. The preferred form is a thunk (`call get_thunk_ecx`, body `mov ecx,[esp]; ret`, as GCC's `__x86.get_pc_thunk.*`). Earlier in the session I said the opposite; that was wrong. Performance only, not correctness.
- Buffered `KEY` (4096-byte buffer, refill with `read` when empty) is worth writing; per-character `read` costs ~a syscall each. Start simple, swap later; only `KEY` changes.
- colorForth (Howerd Oakford's version, verified against its source this session): `eax` = top of stack, `esi` = rest of data stack, `esp` = return stack. `dup` = `lea esi,[esi-4]; mov [esi],eax`, `drop` = `lodsd`. Native/subroutine-threaded. Four cooperative tasks (`main`, `draw`, `serv1`, `serv2`), each with its own stack pair; switch = swap `esp`, with `esi` saved on the return stack. `serv1`/`serv2` are do-nothing placeholders. The only stack check is a clamp in `abort_action` (resets `esp`, and `esi` to `DATA_STACK_0+4` if at or above it), plus a fill pattern and `analyse_stacks` as a measurement aid; the gap below the stacks is never read. Stack addresses were computed from the real `%define` chain and match `StackSizes.f`. Details and line numbers: `docs/research/forth-in-assembly.md`. The file was grepped for stack, task and abort code, not read line by line.
- JONESFORTH's dictionary comes from `brk`, fixed 64 KiB, no growth or bounds check on `HERE`, and is never executed as data, so it needs no RWX memory.
- **Why JONESFORTH uses `brk`** (comment at `jonesforth.S:2243-2268` in the local copy): the author calls the data segment "completely analogous to the C heap" that "grows upwards as new FORTH words are defined". He asks the kernel for its start with `brk(0)` because the GNU linker inserts a random "build ID" segment and ASLR makes the placement unpredictable. The return stack and input buffer are static `.bss` buffers. The source gives no reason for not using a `.bss` array for the dictionary; "it grows like a heap, and `SYS_BRK` is exported to Forth (line 1175)" is my inference.
- **Does the dictionary need to be executable?** By threading model (reasoning, not tested):
  - Indirect threaded: no. Cells and codewords are addresses read as data; the code they point to is in `.text`. NX blocks instruction fetch, not reads, so a read-write heap is fine.
  - Direct threaded: yes, if each colon word starts with machine code (e.g. `call DOCOL`).
  - Subroutine threaded: yes, the dictionary holds `call rel32` and `ret`.
  - Also yes for a runtime assembler (`CODE` words) or inlining.
- **`brk` instead of `mmap` in the PoC** (sketch written in the conversation, NOT assembled or run): `brk(0)` for the start (syscall 12 on x86-64, 45 on i386), `brk(start + BLOCK_SIZE)` to grow, then `mprotect` (10) with `PROT_RWX`, because heap pages are read-write only. A failed raw `brk` returns the unchanged old break, not `-errno`, so check `rax >= requested`. Pass a page-aligned address to `mprotect`. After each later growth, new pages need `mprotect` again, or reserve a large region once (pages are only committed when touched).
- **Subroutine threading and `call rel32` reach** (reasoning, not tested): `call rel32` reaches ±2 GB. On x86-64 a `brk` heap sits right after the static non-PIE binary, near `.text` (the break is randomized, I believe by a small amount, unverified), so plain `rel32` calls reach the primitives. An `mmap` block normally lands near 0x7fxx_xxxx_xxxx, too far. Fixes with `mmap`: `MAP_32BIT` (x86-64 Linux, unverified here), a hint address near `.text`, copying the primitives into the block, or `mov rax, imm64; call rax`. No such issue on i386. Subroutine threading also forces `rsp` to be the return stack, so the data stack moves to a register (colorForth style), and the PoC's `jmp rbx` return becomes `call block` / `ret`.
- **`.bss` does not grow the executable** (tested, 1 MB `resb`): file stays 4736 bytes; the `LOAD` header shows filesz 0 and memsz 0x100000. The same 1 MB in `.data` gives a 1,057,392-byte file. Pages are zero-filled and only committed when touched. So a large `.bss` dictionary costs nothing in file size. Whether `ld` accepts a `nobits` section with `exec write` was not tested.

## Sources found

Full, cited findings (with a Corrections section and what could not be verified): `docs/research/forth-in-assembly.md`. Read it before relying on anything below.

- https://github.com/Howerd/colorForth, file `cf2023.nasm` (raw: `https://raw.githubusercontent.com/Howerd/colorForth/master/cf2023.nasm`, ~287k characters; I read all of it only through targeted summaries). Also `StackSizes.f` (not opened).
- https://colorforth.github.io/forth.html (register/instruction table), https://colorforth.github.io/cf.htm.
- JONESFORTH: https://github.com/nornagon/jonesforth/blob/master/jonesforth.S (the research note used this mirror).
- Also suggested to the user: Brad Rodriguez, "Moving Forth" (https://www.bradrodriguez.com/papers/moving1.htm); `man 2 syscall`, kernel `arch/x86/entry/syscalls/syscall_64.tbl`; Intel SDM Vol. 2 for `MOVS`, `REP`, `LEA`, `CALL`.

## Environment notes

- `WebSearch` fails in this setup (proxy rejects the tool). `WebFetch` works for known URLs.
- NASM facts verified by running: `lea rsi, msg` and `lea rsi, [msg]` are identical (absolute); `[rel msg]` is RIP-relative; `msg_size: equ` and `msg_size equ` are identical; a jump into `.data` segfaults; `section .jit progbits alloc exec write` gives an RWX segment (ld warns).

## Open questions for the next session

1. Which register assignment for the data stack, return stack, instruction pointer, working register (JONESFORTH-style `rsp`/`rbp`/`rsi`/`rax`, or colorForth-style)? Not decided.
2. Fixed RWX `.jit` section or `mmap` for the dictionary? Leaning toward the section as a simplification, with `mmap` later.
3. Whether to port JONESFORTH's `KEY`/`WORD` to NASM first, or write the inner interpreter first.

## Suggested skills

- `research`: the JONESFORTH and colorForth findings are now in `docs/research/forth-in-assembly.md`; use it again only for new questions (e.g. the parts of `cf2023.nasm` and `jonesforth.f` not read yet).
- `superpowers:brainstorming`: before choosing the register assignment and threading model, since the code isn't designed yet.
- `grilling`: to stress-test the register and stack-layout decisions before building.
- `superpowers:verification-before-completion`: run `make test` and confirm output before claiming anything works.
