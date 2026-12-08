# Forth in x86 assembly: primary-source research note

Date: 2026-12-08. Companion to [`NEXT_STEP.md`](../../NEXT_STEP.md) (summary) and [`README.md`](../../README.md) (what the PoC proves). This note adds line-level evidence and verification and does not repeat their content. Everything in `NEXT_STEP.md` marked "from memory" is re-checked here.

Conventions: `jf.S:N` = line N of `jonesforth.S` (version 1.47, `$Id: jonesforth.S,v 1.47 2009-09-11`, fetched from <https://raw.githubusercontent.com/nornagon/jonesforth/master/jonesforth.S>, 2314 lines). `cf:N` = line N of `cf2023.nasm` (header "cf2023.nasm 2023 Apr 04 MD5 roomed-zebra", 287477 bytes, fetched from the raw URL of <https://github.com/Howerd/colorForth>). Line numbers are from the files as fetched on the date above. "UNVERIFIED" means I did not find it in a primary source.

## Corrections (read first)

1. **Call/pop "get PC" does unbalance the return predictor.** You asked me to find a note that a call to the next instruction does not unbalance the return-stack predictor. I found the opposite, in the primary text. Agner Fog, *Optimizing subroutines in assembly language* (updated 2025-12-18), calls the `call refpoint` / `pop ecx` form "Example 3.5b. Bad method!" and says: "it has a call instruction that is not matched by a return. This will cause subsequent returns to be mispredicted on many CPUs." His recommended form is a thunk (`call get_thunk_ecx`, body `mov ecx,[esp]` / `ret`). Section 5 has details. The README's wording ("the stack is balanced") is true for the data stack but says nothing about the predictor. I found no source saying the pattern is free. This is a performance issue only, not a correctness one.
2. **JONESFORTH does not give a direct-threaded NEXT.** The source discusses direct threading at length (jf.S:227-330) but its `NEXT` is only the indirect one, `lodsl; jmp *(%eax)` (jf.S:306-309). There is no `jmp *%eax` anywhere in the file (grep: only `jmp *(%eax)` at 308, 2141, 2209). The text is also self-contradictory: jf.S:316 says of `lodsl; jmp *(%eax)` "The above describes what is known as direct threaded code", then jf.S:330-331 says "I lied about JMP *(%eax)", and jf.S:346 says "The extra indirection is the reason for the brackets in JMP *(%eax)", and jf.S:428 says "This is indirect threaded code." Do not copy its terminology. For this project's direct-threaded NEXT you must derive `lodsq; jmp rax` yourself.
3. **`NEXT_STEP.md` says colorForth has "no underflow check code found". That is nearly right, but there is one clamp.** `abort_action` (cf:5155 onward) does `mov esp, RETURN_STACK_0`, then `cmp esi, ( DATA_STACK_0 + 4 )` / `jc .forward2` / `mov esi, ( DATA_STACK_0 + 4 )` (cf:5165-5168). If `esi` is at or above the empty position, it is reset to the empty position. This is an error-recovery reset, not a per-operation check. There is also a `0x55555555` fill of all stack memory (cf:5824-5829) with a display routine that counts non-`U` cells (`analyse_stacks`, cf:6244+). No code compares `esi` against the gap.
4. **`NEXT_STEP.md` says the JONESFORTH data stack size is "bounded by `ulimit -s`".** I found no mention of this in the source. It is general Linux behaviour, UNVERIFIED here. What the source does say: the data stack is "the ordinary parameter stack" set up by Linux (jf.S:556, 1218-1220). There is no overflow or underflow check anywhere (section 1).
5. Not a contradiction, but a precision: `S0` is saved at jf.S:568 but never read by the assembly. Only Forth code in `jonesforth.f` reads it (`.S`, `DEPTH`, argv access).
6. **Minor, for the colorForth register table:** the 2001 page lists `EBX` and `EBP` as "unused", but `cf2023.nasm` defines `_SCRATCH_` as `ebx` (cf:125). The page is old (see section 2).

Everything else in your list is confirmed below.

---

## 1. JONESFORTH (`jonesforth.S` v1.47)

The original at <http://git.annexia.org/?p=jonesforth.git> was unreachable from this machine (HTTP 000 on `a=blob_plain`). I used the `nornagon/jonesforth` copy. The `$Id` header says 1.47, matching `JONES_VERSION` (jf.S:8). I did not diff it against the original.

| Your claim | Verdict | Evidence |
|---|---|---|
| NEXT is `lodsl; jmp *(%eax)` (indirect threaded) | Confirmed (with the terminology caveat in Corrections 2) | jf.S:306-309: `.macro NEXT` / `lodsl` / `jmp *(%eax)` / `.endm`. jf.S:428 "This is indirect threaded code." |
| `%esp` is the data stack | Confirmed | jf.S:464 "we are using the normal stack pointer (%esp) for the parameter stack" |
| `%ebp` is the return stack, with PUSHRSP/POPRSP macros | Confirmed | jf.S:465-466 "We will use the i386's 'other' stack pointer (%ebp ...) for our return stack". jf.S:474-482: PUSHRSP = `lea -4(%ebp),%ebp` + `movl \reg,(%ebp)`; POPRSP = `mov (%ebp),\reg` + `lea 4(%ebp),%ebp`. The `lea` form is used to avoid changing flags (my inference, not stated). |
| DOCOL pushes `%esi` on the return stack and sets `%esi = %eax+4` | Confirmed | jf.S:501-505: `PUSHRSP %esi` / `addl $4,%eax` / `movl %eax,%esi` / `NEXT`. `%eax` is the codeword address because NEXT jumped through it (jf.S:491-493). |
| Initial `%esp` saved in a variable S0 | Confirmed | jf.S:568 `mov %esp,var_S0`. The variable is declared at jf.S:1132 `defvar "S0",2,,SZ` (`SZ` is only the dictionary-entry label; the storage is `var_S0`, via the `defvar` macro at jf.S:1107-1114). jf.S:1125: "S0 Stores the address of the top of the parameter stack." |
| `RETURN_STACK_SIZE` is 8192, in `.bss` | Confirmed | jf.S:2283 `.set RETURN_STACK_SIZE,8192`; jf.S:2286-2291 `.bss` / `.align 4096` / `return_stack:` / `.space RETURN_STACK_SIZE` / `return_stack_top:`. Return stack grows down from `return_stack_top`, loaded into `%ebp` at jf.S:569. |
| KEY uses a 4096-byte buffer with currkey/bufftop, refilled by `read(0,...)` | Confirmed | `BUFFER_SIZE` = 4096 (jf.S:2284), buffer in `.bss`, 4096-aligned (jf.S:2294-2296). Diagram at jf.S:1256-1266. `_KEY` is jf.S:1273-1296: if `currkey >= bufftop` (`jge 1f`), it does `read(0, buffer, BUFFER_SIZE)` with `int $0x80`; `test %eax,%eax` / `jbe 2f` (jf.S:1290-1291) exits the program on `<= 0`. `currkey`/`bufftop` are `.data` words (jf.S:1301-1305). |
| `_KEY`/`_WORD`/`_FIND` are `call`ed and take args in registers | Confirmed | `KEY` is `call _KEY` + `push %eax` (jf.S:1269-1271). `_WORD` returns "%ecx = length, %edi = pointer to word" (jf.S:2091); `_FIND` returns "%eax = pointer to header or 0" (jf.S:2096); `_TCFA` takes the entry in `%edi` (jf.S:2104); `_NUMBER` (jf.S:2114). The `ret`s are plain machine `ret`s, so they never touch the data stack because nothing is pushed or popped around them. |
| Source discusses direct threading as an alternative and gives its NEXT | **Partly wrong.** It discusses it, but gives no direct NEXT. | See Corrections 2. Section header "DIRECT THREADED CODE" at jf.S:227; "INDIRECT THREADED CODE" at jf.S:333. The text at jf.S:333-336 says direct threading "is interesting but only if you want to just execute a list of functions written in assembly language". |

Also asked:

- **How the data stack is initialised.** It is not. The kernel's process stack is used as is, and `_start` just records `%esp` in `var_S0` (jf.S:566-568). `_start` also does `cld` (jf.S:567), which matters for topic 6. S0 points at `argc`: jonesforth.f 1460-1467 says "Starting at S0, S0 itself points to argc ... S0+4 points to argv[0]". Comment at jf.S:556: "NB: Linux gives us the ordinary parameter stack already". `DSP@` / `DSP!` (jf.S:1222-1229) read/write `%esp` directly.
- **Underflow/overflow checks.** None found. grep of the assembly for "underflow", "overflow", or any compare against `var_S0` found nothing relevant. The only mention is "NO checking for overflow" about the 32-byte word buffer (jf.S:1345) and "ignore overflow" in an arithmetic word (jf.S:793). `QUIT` resets only the return stack (`R0 RSP!`, jf.S:2082). Stack depth is available only from Forth: `DEPTH` is `S0 @ DSP@ - 4-` (jonesforth.f 421-424), and `.S` loops `DUP S0 @ <` (jonesforth.f 326-336). Neither is used as a guard.
- **Dictionary memory.** Allocated with `brk`, not static `.data` or `mmap`. `set_up_data_segment` (jf.S:2268-2278): `brk(0)` to find the start, store in `var_HERE`, add `INITIAL_DATA_SEGMENT_SIZE` (`.set ... 65536`, jf.S:2267), then `brk(HERE+65536)`. The comment (jf.S:2251-2258) says they ask the kernel where the data segment starts because of the "build ID" segment and address-space randomization. Size is **65536 bytes (64 KiB)**, fixed. I found no code that grows it later (`SYS_BRK` is only exported as a Forth constant, jf.S:1175), and `,` / `CREATE` do not check `HERE` against a limit (jf.S:1783-1833, no compare). The build line in the header is `gcc -m32 -nostdlib -static -Wl,-Ttext,0 -Wl,--build-id=none` (jf.S:5). The memory comes from `brk`, so it is not executable by default: JONESFORTH threads addresses and never executes dictionary bytes as code, so it does not need RWX. This is a relevant difference from this PoC's design.
- Other facts: `.data` is used for variables and the 32-byte `word_buffer` (jf.S:1400-1404). The Forth built-ins and primitives live in `.text`, read-only code. `SYSCALL0..3` words exist (jf.S:2191-2197 text, `defcode "SYSCALL0"` at jf.S:2236; `int $0x80`, "Result (negative for -errno)"), so JONESFORTH exposes raw syscalls with `-errno` return.

## 2. colorForth (Howerd Oakford, `cf2023.nasm`)

Repo HEAD at fetch time: commit `47836bd538ba7c86dd2a382c232d26f3257dc4d9`, dated 2023-07-15 (GitHub API). The file is a BIOS-boot, 32-bit protected-mode program, not a Linux program (cf:612 `jmp main_32bit`; cf:784-796 sets up PIC/IDT). Its Forth primitives are native code; see "threading" below.

### Register and macro claims

| Claim | Verdict | Evidence |
|---|---|---|
| `eax` is TOS, macro `_TOS_` | Confirmed | cf:121 `%define _TOS_ eax` (also `_TOS_x_ ax`, `_TOS_l_ al`, cf:122-123). `_SCRATCH_` is `ebx` (cf:125). |
| `esi` is the data stack pointer | Confirmed | cf:791 `mov esi, ( DATA_STACK_0 + 4 )` "setup our data stack pointer" |
| `esp` is the return stack | Confirmed | cf:790 `mov esp, RETURN_STACK_0` "setup the return stack pointer" |
| `_DUP_` = `lea esi,[esi-4]` + `mov [esi],_TOS_` | Confirmed | cf:131-135 (a `sub esi, byte 0x04` alternative is commented out because it sets flags; comment on the `lea`: "does not set the flags") |
| `_DROP_` = `lodsd` | Confirmed | cf:147-149 |
| Also | `_SWAP_` = `xchg _TOS_, [ esi ]` (cf:137-139); `_OVER_` = `sub esi,4` / `mov [esi],_TOS_` / `mov _TOS_,[esi+4]` (cf:141-145) | |
| `main_32bit` sets `esp` / `esi` | Confirmed | cf:784-791. `c_` ("clear the data stack") resets `esi` to `DATA_STACK_0 + 4` (cf:1207-1209). |

### Stack memory: computed from the actual `%define` chain (cf:92-116)

Inputs: `DATA_STACK_SIZE_0..3` = `$400, $500, $100, $100`; `DATA_STACK_SIZE_GAP` = `$100` ("leave space under the last data stack to check for underflow", cf:96); `RETURN_STACK_SIZE` = `$100` (cf:98); `RETURN_STACK_0` = `$7800` ("top of stack memory area", cf:101). I computed these with Python, and `StackSizes.f` in the repo (which embeds the output of `tt_showStacks`, after a `\\`) prints the same numbers.

| Name | Definition (cf line) | Value |
|---|---|---|
| RETURN_STACK_0 | `$7800` (101) | 0x7800 |
| RETURN_STACK_1 | `_0 - $100` (102) | 0x7700 |
| RETURN_STACK_2 | (103) | 0x7600 |
| RETURN_STACK_3 | (104) | 0x7500 |
| DATA_STACK_0 | `RETURN_STACK_3 - $100` (107) | 0x7400 |
| DATA_STACK_1 | `_0 - $400` (108) | 0x7000 |
| DATA_STACK_2 | `_1 - $500` (109) | 0x6B00 |
| DATA_STACK_3 | `_2 - $100` (110) | 0x6A00 |
| STACK_MEMORY_START | `_3 - $100 - GAP($100)` (111) | 0x6800 |
| TOTAL_STACK_SIZE | `RETURN_STACK_0 - STACK_MEMORY_START` (114) | 0x1000 (4096 bytes) |
| STACK_ANALYSIS_BUFFER | `STACK_MEMORY_START - 0x200` (116) | 0x6600 |

Reading: `DATA_STACK_n` is the *top* of task n's data stack (stacks grow down), so task n's data stack occupies `[DATA_STACK_{n+1}, DATA_STACK_n)`: main 0x400 bytes (0x7000-0x7400), draw 0x500 bytes (0x6B00-0x7000, the "BIG data stack for the show task" per cf:108, "must be > $400 for colorForth 'Life' program to work", cf:93), serv1 0x100, serv2 0x100 (0x6900-0x6A00), then the gap 0x6800-0x6900 below the last stack. Initial `esi` is `DATA_STACK_0 + 4` = 0x7404, one cell above the top, because `eax` caches TOS: the first `_DUP_` stores at 0x7400. `StackSizes.f` also contains an older, different layout (`DATA_STACK_SIZE` = 0x200 for all) after a second `\\` section; that is not what `cf2023.nasm` uses. The return stack must be below 64 KiB "for the BIOS calls to work" (cf:90).

### Underflow/overflow

- Reserved gap: yes (above). No code was found that reads or compares against `STACK_MEMORY_START` or the gap.
- `warm` fills `[STACK_MEMORY_START, +TOTAL_STACK_SIZE)` with `0x55555555` (cf:5824-5829), and `analyse_stacks` (cf:6244-6280) counts cells that are not that pattern, to show stack high-water marks. It is a measurement aid, not a check.
- The only `esi` comparison against a stack bound is the abort clamp (Corrections 3). `rquery` (`r?`, cf:5181 onward) computes return stack depth as `(RETURN_STACK_0 - esp) >> 2`.
- grep of the whole file for `underflow`/`overflow` finds only the comment at cf:96 and an unrelated comment.

### Multitasking (cf:1040-1230)

| Claim | Verdict | Evidence |
|---|---|---|
| Cooperative, save slots main/draw/serv1/serv2 | Confirmed | cf:1087-1095: labels `main:`, `draw:`, `serv1:`, `serv2:`, each `dd 0` ("new stack location") followed by `call resume`; the last ends with `jmp short round` ("loop forever between 3 stacks", cf:1095, comment says 3 but there are 4 slots) |
| `me` points to the current slot | Confirmed | cf:1055-1061: `me: dd main`, then `x_screenTask`, `x_serverTask`, `x_serverTask2` (all `dd nul`) |
| `pause_` pushes TOS and `esi`, saves `esp` in `[me]` | Confirmed | cf:1065-1071: `_DUP_` (TOS onto the data stack), `push esi` (onto the return stack), `mov _TOS_,[me]`, `mov [_TOS_],esp`, `add _TOS_,4`, `jmp _TOS_` (jumps to the `call resume` that follows the slot) |
| `resume` restores | Confirmed | cf:1073-1080: `pop _TOS_` (the address pushed by `call resume`, i.e. the next slot), `mov esp,[_TOS_]`, `mov [me],_TOS_`, `pop esi`, `_DROP_`, `ret` |
| `activate` / `activate1` / `activate2` | Confirmed | cf:1098-1107 (draw: stacks `DATA_STACK_1 - 4`, `RETURN_STACK_1 - 4`), cf:1146-1155 (serv1: `_2`), cf:1177-1186 (serv2: `_3`). Each builds an initial stack frame and stores the new `esp` in the slot. |
| Header comment says three tasks, code has four | Confirmed | cf:1044 "This version of colorforth has three tasks; main (the quit loop), draw (user defined), and serve (also user defined)"; the comment at cf:1044-1049 also says "Each has two grows-down stacks" |
| serv1/serv2 are do-nothing placeholders set in `warm:` | Confirmed | cf:5833-5835: `call initserv1_ ; sets up do-nothing "serv1" task`, `call initserv2_ ; sets up do-nothing "serv2" task ToDo: fix the serv2 task...`. `initserv1_` is `call serv1_` / `ret` (cf:1169-1172). The task loop is `call [x_serverTask]` / `xor _TOS_,_TOS_` / `call pause_` (cf:1157-1166), and `x_serverTask` is `nul`. `empty_` also re-inits them (cf:1226-1228). |

Note for topic 5: the slot layout in `round`/`main`/`draw` uses `call resume` as a "get address of the following data" trick: the `call` pushes the address of the next `dd`, and `resume` pops it. It is a call-without-return, so by the Agner Fog text in section 5 it would unbalance the return predictor, but it only runs at task switch.

Threading: no NEXT, no inner interpreter. The compiler emits machine code. `cf:1375` writes `mov eax, imm32` for literals (opcode `0xB8`, `_MOV_TOS_LIT_`, cf:129), and the opcode table at <https://colorforth.github.io/forth.html> lists `word` as `call` and `;` as `ret` (so subroutine-threaded/native, not direct- or indirect-threaded).

### Cross-check with <https://colorforth.github.io/forth.html>

Page header: "Updated 2001 July 12" (so it describes the original Pentium colorForth, not `cf2023`). Fetched and read in full.

| Item | forth.html | cf2023.nasm |
|---|---|---|
| EAX | "stack (1st number on Data stack)" | Matches (`_TOS_`) |
| ESI | "byte pointer to 2nd number on Data stack" | Matches |
| ESP | "byte pointer to top of Return stack" | Matches |
| EDX | "address register A" | Not checked in detail (UNVERIFIED) |
| EDI | "dword pointer to next word to be interpreted" | Not checked |
| EBX, EBP | "unused" | `ebx` is `_SCRATCH_` in cf2023 (cf:125); differs |
| dup | `lea ESI, ESI-4; mov [ESI], EAX` | Matches cf:131-135 |
| drop | `lodsd` | Matches cf:147-149 |
| over | `dup; mov EAX,[ESI+4]` | Matches cf:141-145 in effect |
| `;` / word | `ret` / `call` (op 6, 2); `word ;` is `jmp` (tail recursion) | Not checked in code |
| "ESP and ESI hold byte addresses" | yes | Consistent |

## 3. Linux syscall interfaces used by the PoC

### x86-64 (`syscall`)

- Convention, from the psABI (x86-64, GitLab `x86-psABIs/x86-64-ABI`, `kernel.tex`, section "AMD64 Linux Kernel Conventions", which I believe is Appendix A.2 but did not see the number in the rendered PDF; the section heading in the source is `\section{AMD64 Linux Kernel Conventions}`):
  - "The kernel interface uses `%rdi`, `%rsi`, `%rdx`, `%r10`, `%r8` and `%r9`."
  - "A system-call is done via the `syscall` instruction. The kernel clobbers registers `%rcx` and `%r11` but preserves all other registers except `%rax`."
  - "The number of the syscall has to be passed in register `%rax`."
  - "System-calls are limited to six arguments, no argument is passed directly on the stack."
  - "Returning from the `syscall`, register `%rax` contains the result of the system-call. A value in the range between -4095 and -1 indicates an error, it is `-errno`." This is the `-4095` check (`cmp rax, -4095` / `jae fail`, unsigned).
- Kernel side: `arch/x86/entry/entry_64.S` header (commit `36727e33dc6a7655d52370afb22696a0b418d70c`, lines 62-76): "64-bit SYSCALL saves rip to rcx, clears rflags.RF, then saves rflags to r11", "rax system call number", "rcx return address", "r11 saved rflags", "rdi arg0, rsi arg1, rdx arg2, r10 arg3, r8 arg4, r9 arg5".
- `man 2 syscall` (man-pages 6.7, 2023-10-31) table: x86-64: instruction `syscall`, syscall number in `rax`, return value `rax`, second return `rdx`; args `rdi rsi rdx r10 r8 r9`. It says only that "some architectures may indiscriminately clobber other registers not listed here" and does **not** state the rcx/r11 clobber. Use the psABI or the kernel source for that.

### i386 (`int $0x80`)

- `man 2 syscall`: i386: `int $0x80`, number in `eax`, return `eax` (second `edx`), args `ebx ecx edx esi edi ebp`.
- Preserved registers: the README says `int 0x80` preserves everything except `eax`. I did not find that in a document. I tested a `write` on this machine (32-bit binary, kernel 7.0): `ebp`, `esi`, `edi`, `ecx`, `edx` were unchanged after `int 0x80` (exit code 0). `ebx` not tested. This is an observation, not a spec.

### Numbers (kernel at commit `36727e33dc6a`, files fetched from raw.githubusercontent.com)

| Call | x86-64 `syscall_64.tbl` | i386 `syscall_32.tbl` |
|---|---|---|
| read | 0 (line 12) | 3 (line 18) |
| write | 1 (line 13) | 4 (line 19) |
| mmap | 9 (`sys_mmap`, line 21) | 90 (`sys_old_mmap`, compat `compat_sys_ia32_mmap`, line 105) |
| mmap2 | does not exist on x86-64 (man 2 mmap2: "This system call does not exist on x86-64") | 192 (`sys_mmap_pgoff`, line 207) |
| brk | 12 (line 24) | 45 (line 60) |
| exit | 60 (line 72) | 1 (line 16) |

### mmap argument details

- x86-64 `mmap` takes six register args (`arch/x86/kernel/sys_x86_64.c`, `SYSCALL_DEFINE6(mmap, ...)`, lines 89-97): `if (off & ~PAGE_MASK) return -EINVAL;` then `ksys_mmap_pgoff(..., off >> PAGE_SHIFT)`. So the offset is in bytes and must be page-aligned.
- i386 `old_mmap` (90) takes **one** argument, a pointer to a struct. The compat version is in `arch/x86/kernel/sys_ia32.c:215-235`: `struct mmap_arg_struct32 { unsigned int addr, len, prot, flags, fd, offset; }` (six 32-bit words, in this order), "Linux/i386 didn't use to be able to handle more than 4 system call parameters, so these system calls used a memory block for parameter passing", `offset` in bytes and must be page-aligned (`if (a.offset & ~PAGE_MASK) return -EINVAL;`). I did not fetch the native-32-bit-kernel `sys_old_mmap` (`sys_i386_32.c`), so for a pure 32-bit kernel the struct layout is UNVERIFIED (expected to be identical).
- i386 `mmap2` (192): same six args in registers (`ebx ecx edx esi edi ebp`); `man 2 mmap2`: "the final argument specifies the offset into the file in 4096-byte units (instead of bytes, as is done by mmap(2)). This enables applications that use a 32-bit off_t to map large files (up to 2^44 bytes)." Matches `poc_32.s:SYS_MMAP2`, offset 0.
- Return: `man 2 mmap` documents `-1`/`MAP_FAILED` for the glibc wrapper only; for the raw syscall the psABI rule above applies (`-errno` in `-4095..-1`). `poc_32.s` uses `MMAP_ERR_MIN equ -4095` and `cmp eax, MMAP_ERR_MIN` / `jae fail` (lines 20, 45-46), which is the right check for raw syscalls.

### Constants (`include/uapi/asm-generic/mman-common.h` and `include/uapi/linux/mman.h`, same commit)

| Name | Value | Where |
|---|---|---|
| PROT_NONE | 0x0 | mman-common.h:16 |
| PROT_READ | 0x1 | :10 |
| PROT_WRITE | 0x2 | :11 |
| PROT_EXEC | 0x4 | :12 |
| MAP_SHARED | 0x01 | linux/mman.h:17 |
| MAP_PRIVATE | 0x02 | linux/mman.h:18 |
| MAP_FIXED | 0x10 | mman-common.h:22 |
| MAP_ANONYMOUS | 0x20 | mman-common.h:23 |

I did not open `arch/x86/include/uapi/asm/mman.h` (GitHub rate-limited the request), so whether x86 overrides any of these is UNVERIFIED, but x86 is known to only add `MAP_32BIT` and related, and the PoC's runs show these values working. `MAP_ANON` is documented as a synonym for `MAP_ANONYMOUS` in `man 2 mmap`, and "some implementations require fd to be -1 if MAP_ANONYMOUS (or MAP_ANON) is specified" (man 2 mmap, MAP_ANONYMOUS entry).

## 4. NASM facts

Manual: <https://www.nasm.us/doc/> (the live manual is the NASM 3.02 text, fetched 2026-12-08; the local assembler is NASM 2.16.01). Anchors are `id="section-X.Y"` in the HTML, e.g. <https://www.nasm.us/doc/nasm03.html#section-3.3>.

| Topic | Section (page) | What it says (quote) |
|---|---|---|
| Effective addresses, brackets | 3.3 Effective Addresses (nasm03.html) | "they consist of an expression evaluating to the desired address, enclosed in square brackets" ; "Anything not conforming to this simple system is not a valid memory reference in NASM, for example `es:wordvar[bx]`." |
| LEA special case | 7.5 `masm`: MASM compatibility (nasm07.html) | "In addition, NASM now natively supports, regardless of whether this package is used or not: ... A pure offset can be given to LEA without square brackets: `lea rax,[foo]` standard syntax / `lea rax,foo` also accepted". So the brackets-optional form is native and applies to `lea` only. Verified locally: `lea rsi, msg` == `lea rsi, [msg]` (your result). |
| 64-bit addressing default | 3.3 | "In 64-bit mode, NASM will by default generate absolute addresses. The REL keyword makes it produce RIP-relative addresses. ... The keyword ABS overrides REL." |
| `DEFAULT` | 8.2 DEFAULT: Change the assembler defaults; 8.2.1 REL, ABS (nasm08.html) | "DEFAULT REL is specified, REL is default, unless overridden with the ABS specifier, except when used with an FS or GS segment override." "DEFAULT REL is likely to become the default setting in a future version of NASM. Specify DEFAULT ABS explicitly if you need your code to avoid relative offsets." |
| `equ` | 3.2.4 EQU: Defining Constants (nasm03.html) | "when EQU is used, the source line must contain a label ... This definition is absolute, and cannot change later." Example `msglen equ $-message`; "the value of msglen is evaluated once, using the value of `$` ... at the point of definition". |
| Colon on labels | 3.1 Layout of a NASM Source Line (nasm03.html) | "The colon after a label is also optional." with the `-w+orphan-labels` warning for lone labels. This is why `msg_size: equ` and `msg_size equ` are identical. |
| `$` and `$$` | 3.5 Expressions | "`$` evaluates to the assembly position at the beginning of the line containing the expression; so you can code an infinite loop using `JMP $`. `$$` evaluates to the beginning of the current section". |
| `%%label` | 5.6.2 Macro-Local Labels (nasm05.html) | "prefixing `%%` to the label name" ; "The names NASM invents are of the form `..@2345.skip`". Local `.label` rules: 3.9 Local Labels (a leading `.` attaches to the previous non-local label). |
| ELF section attributes | 9.10.2 ELF extensions to the SECTION Directive (nasm09.html); 8.3 SECTION or SEGMENT (nasm08.html) | Qualifiers: `alloc`/`noalloc`, `exec`/`noexec`, `write`/`nowrite`, `progbits`/`nobits`, `align=`. Defaults table: `.text progbits alloc exec nowrite align=16`; `.data progbits alloc noexec write align=4`; `.bss nobits alloc noexec write align=4`; "section names ... other: progbits alloc noexec nowrite align=1"; "Any section name other than those in the above table is treated by default like other". So a custom `.jit` needs `exec write` explicitly. |

Local verification (NASM 2.16.01, `objdump -d -M intel`; temp dir, not the repo):

- `default rel` then `lea rsi, [msg]` gives `48 8d 35 00 00 00 00` (RIP-relative); `lea rsi, [abs msg]` gives `48 8d 34 25 ...` (absolute); `mov rax, [fs:msg]` under `default rel` stays absolute (`64 48 8b 04 25 ...`), as the manual says for FS/GS.
- **Surprise (observed, not documented):** in NASM 2.16.01 a `default rel` that appears *later* in the file also changed an earlier `lea rsi, [msg]` to RIP-relative (output `48 8d 35` for both). I tested with `-O0`, `-O1` and `-Ox` and got the same result. I did not find this in the manual. Put `default rel` at the top of the file, or write `[rel ...]`/`[abs ...]` explicitly, to avoid depending on it.
- `%macro retz` with `%%skip` called twice gave two different symbols `..@3.skip` and `..@4.skip` (matches the manual's `..@NNNN.skip`). `jmp $` assembled to `eb fe`; `mov eax, $` gave the address of that instruction (8).
- Already verified by you and not redone: `[rel msg]` encoding, `equ` colon equivalence, call into `.data` segfault, `section .jit progbits alloc exec write` RWE segment with the ld warning.

## 5. The call/pop "get PC" idiom on i386

- **Intel SDM Vol. 2A, CALL** (Order Number 325383-093US, the combined Vol. 2 PDF I downloaded, page 3-122): "When executing a near call, the processor pushes the value of the EIP register (which contains the offset of the instruction following the CALL instruction) on the stack (for use later as a return-instruction pointer)." So a `call` to the next instruction pushes the address of that next instruction.
- **i386 System V ABI supplement, 4th edition** (SCO-hosted PDF, <https://www.sco.com/developers/devspecs/abi386-4.pdf>, "Position-Independent Function Prologue", Figure 3-36, p. 3-36): `call .L1` / `.L1: popl %ebx` / `addl $_GLOBAL_OFFSET_TABLE_+[.-.L1], %ebx`, with: "The call instruction pushes the absolute address of the next instruction onto the stack. Consequently, the popl instruction pops the absolute address of .L1 into register %ebx." The current i386 psABI (GitLab `x86-psABIs/i386-ABI`, `docs/i386-psABI-2025-08-24.pdf`) no longer contains this sequence; I searched its text for `popl`, `thunk`, and `_GLOBAL_OFFSET_TABLE_` and found nothing. It only says `%ebx` is "callee-saved register; also used to hold the GOT pointer when making function calls via the PLT". So the 4th-edition PDF is the citable source for the sequence.
- **GCC thunk:** GCC emits `call __x86.get_pc_thunk.<reg>` instead of call/pop. Source: `gcc/config/i386/i386.cc` (gcc-mirror master): `get_pc_thunk_name` builds `"__x86.get_pc_thunk.%s"` (line 6713); `output_set_got` emits `call` to it when `flag_pic` (about lines 6872-6880); the thunk body is `mov (%esp), %reg` followed by `ret` (the output is `mov%z0 {%1, %0}` with `xops[1]` a memory ref to the stack pointer, then `fputs ("\tret\n")`, about lines 6830-6832). I did not find prose documentation for it in the GCC manual; the source comment is the only primary evidence.
- **Return predictor:** Agner Fog, *Optimizing subroutines in assembly language* (updated 2025-12-18), section on position-independent code in 32-bit mode: "The only instruction that can read the instruction pointer in 32-bit mode is the call instruction." Then, of the call/pop form: "The method used in example 3.5b is bad because it has a call instruction that is not matched by a return. This will cause subsequent returns to be mispredicted on many CPUs." In the branch-prediction chapter: "The return stack buffer will fail if there is a call without a matching return or a return without a preceding call. It is therefore important to always match calls and returns." Agner Fog's companion manual *The microarchitecture of Intel, AMD and VIA CPUs* (<https://www.agner.org/optimize/microarchitecture.pdf>) says "The return stack buffer has 16 entries" for several Intel cores (it is 8 entries on Atom per the same text), so the imbalance affects only a small, bounded number of later returns. **I did not find Intel or Agner text saying a `call +0` is special-cased.** Newer cores may behave differently; that would need a measurement or a vendor statement (UNVERIFIED).
- Relevance: `poc_32.s:69-75` uses exactly call/pop. Per the text above, that leaves one unmatched call in the return stack buffer. Harmless for a PoC; the thunk form (`call get_pc; ...; get_pc: mov ecx,[esp]; ret`) is the documented-good alternative. For this project's direct-threaded design, a word that needs its own address does not need this trick at all: in an `x86-64` build use `lea rsi, [rel msg]`, and in 32-bit builds an absolute address assembled with `mov` + relocation works for a static non-PIE binary (README line 56-57).

## 6. `rep movsb`

- **Intel SDM Vol. 2B, MOVS/MOVSB/MOVSW/MOVSD/MOVSQ** (4-104..4-107, Order Number 325383-093US): "The address of the source operand is read from the DS:ESI or the DS:SI registers ... The address of the destination operand is read from the ES:EDI or the ES:DI registers." "After the move operation, the (E)SI and (E)DI registers are incremented or decremented automatically according to the setting of the DF flag in the EFLAGS register. (If the DF flag is 0, the (E)SI and (E)DI register are incremented; if the DF flag is 1, the (E)SI and (E)DI registers are decremented.)" "In 64-bit mode ... The 64-bit addresses are specified by RSI and RDI." The ES segment cannot be overridden. It carries a note: "To improve performance, more recent processors support modifications to the processor's operation during the string store operations initiated with MOVS and MOVSB. See Section 7.3.9.3 in the Intel 64 and IA-32 Architectures Software Developer's Manual, Volume 1" (I did not open Vol. 1 section 7.3.9.3).
- **REP** (Vol. 2B, 4-563): count register is CX/ECX/RCX by address size; pseudocode `WHILE CountReg != 0 ... Service pending interrupts (if any); Execute associated string instruction; CountReg := CountReg - 1`. "A repeating string operation can be suspended by an exception or interrupt ... the state of the registers is preserved to allow the string operation to be resumed". Flags affected: none. The page also says "a REP STOS instruction is the fastest way to initialize a large block of memory."
- **Direction flag at entry:** psABI x86-64, `low-level-sys-info.tex` (the "Process Initialization" `rFLAGS` table, `\label{rflags-status}`): `DF` = 0, "Direction forward". The function-call rule in `kernel.tex`/`low-level-sys-info.tex`: "The direction flag `DF` in the rFLAGS register must be clear (set to 'forward' direction) on function entry and return." The i386 psABI I did not check for DF. JONESFORTH defensively runs `cld` in `_start` (jf.S:567). The PoC copies right after entry, so DF is 0 by the psABI, but a Forth that calls out to anything must keep it clear.
- **ERMSB** (Intel 64 and IA-32 Architectures Optimization Reference Manual Vol. 1, Document #248966-051, October 2026, section 3.7.6 "Enhanced REP MOVSB and STOSB Operation"): "Beginning with processors based on Ivy Bridge microarchitecture, REP string operation using MOVSB and STOSB can provide both flexible and high-performance REP string operations ... enumerated by ... CPUID:(EAX=7H, ECX=0H):EBX.[bit 9] = 1." 3.7.6.1 "Fast Short REP MOVSB": from Ice Lake Client, applies to "string lengths between 1 and 128 bytes", flag `CPUID[EAX=7H,ECX=0H].EDX.FAST_SHORT_REP_MOVSB[bit 4]`. 3.7.6.2: for memcpy "REP MOVSB will provide even more compact benefits in code size and better throughput than ... REP MOVSD+B", but on Ivy Bridge it "might not reach the same level of throughput as using 256-bit or 128-bit AVX alternatives". Table 3-5 text: "For memcpy length less than 128 bytes, using Enhanced REP MOVSB and STOSB is slower than what's possible using 128-bit AVX, due to internal start-up overhead in the REP string." Also "Software that use enhanced REP MOVSB/STOSB must check its availability by verifying CPUID.(EAX=07H, ECX=0):EBX.[bit 9] reports 1." I did not copy any numbers from Table 3-5 (they are relative, vendor-specific, and not needed here). For a copy of a few dozen bytes into a JIT block, `rep movsb` is correct on any x86 and the performance question is immaterial.

## 7. Buffered input vs one `read()` per character

- `man 2 read` (man-pages 6.7): "It is not an error if this number is smaller than the number of bytes requested; this may happen for example because fewer bytes are actually available right now (maybe because we were close to end-of-file, or because we are reading from a pipe, or from a terminal), or because read() was interrupted by a signal." So a refill loop must accept short reads. JONESFORTH handles this by treating whatever `read` returned as the valid range (`bufftop = buffer + n`, jf.S:1292-1293).
- `man 7 pipe`: "If a process attempts to read from an empty pipe, then read(2) will block until data is available." (lines 30-33 of the rendered page). Reads from a pipe return what is there, up to the size requested.
- `man 3 termios`, "Canonical and noncanonical mode": canonical mode is the default. "Input is made available line by line. An input line is available when one of the line delimiters is typed (NL, EOL, EOL2; or EOF at the start of line)." "A read(2) returns at most one line of input; if the read(2) requested fewer bytes than are available in the current line of input, then only as many bytes as requested are read, and the remaining characters will be available for a future read(2)." "The maximum line length is 4096 chars (including the terminating newline character)". So on a terminal a 4096-byte buffer refill returns one line at a time, and a one-byte `read` per character on a terminal would still be served from the kernel's line buffer. Noncanonical mode (`MIN`/`TIME`) is a separate case; JONESFORTH does not change the terminal mode (no `termios` use found in jf.S).
- At end of file `read` returns 0 (man 2 read: "zero indicates end of file"), and `_KEY` exits on `<= 0` (jf.S:1291), including errors such as `-EINTR` (my observation: it does not retry on signal interruption; UNVERIFIED how likely that is in practice).
- Syscall timing numbers: **none found.** NEXT_STEP.md's "costs ~a syscall each" is a qualitative statement; I found no primary source with a measured per-syscall cost and did not invent one. A measurement would need `perf`/`strace -c` on this machine and would depend on mitigations in the running kernel.

## Open questions / not found

- Original JONESFORTH repo (`git.annexia.org`) unreachable; text from the `nornagon` mirror, not diffed against the original.
- Whether `arch/x86/include/uapi/asm/mman.h` changes any `MAP_*`/`PROT_*` value (rate-limited). Native 32-bit `sys_old_mmap` struct layout not fetched (compat layout seen).
- The Appendix number for the AMD64 Linux kernel conventions (I saw only the section title in the LaTeX source, not "A.2" in a rendered PDF).
- GCC documentation (prose) on `__x86.get_pc_thunk`: only the source was found.
- No primary text found saying call-to-next-instruction is exempt from return-stack-buffer imbalance (the available text says the opposite; newer CPUs UNVERIFIED).
- Intel SDM Vol. 1 section 7.3.9.3 (fast-string operation) not opened; i386 psABI DF-at-entry statement not checked.
- colorForth: EDX/EDI roles and the `jmp`/`call`/`ret` encodings in `forth.html` not matched to `cf2023.nasm` code. I did not read all 7000+ lines; searches were by `grep` for the stack, multitasking and abort code, so other stack checks in unrelated routines (editor, keypad) cannot be fully excluded (none turned up for `underflow`/`overflow`/`cmp esi`).
- Whether the "stack depth" `DEPTH`-style checks should be in the first inner interpreter: a design question, not a research one (see `NEXT_STEP.md`, open questions 1-3).
