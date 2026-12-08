# Handoff: learning to implement Forth in x86 / x86-64 assembly

Repo: `/home/sebastien-roccaserra/Developer/Self/forth-asm-poc` (NASM, GNU `ld`, no libc, Linux).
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

## Sources found

Full, cited findings (with a Corrections section and what could not be verified): `docs/research/forth-in-assembly.md`. Read it before relying on anything below.

- https://github.com/Howerd/colorForth, file `cf2023.nasm` (raw: `https://raw.githubusercontent.com/Howerd/colorForth/master/cf2023.nasm`, ~287k characters; I read all of it only through targeted summaries). Also `StackSizes.f` (not opened).
- https://colorforth.github.io/forth.html (register/instruction table), https://colorforth.github.io/cf.htm.
- JONESFORTH: https://github.com/nornagon/jonesforth/blob/master/jonesforth.S (not fetched this session).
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
