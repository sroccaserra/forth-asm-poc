.PHONY: test
test: test_64 test_32

.PHONY: test_64
test_64: poc_64
	./poc_64

poc_64: poc_64.o
	ld -o $@ $<

poc_64.o: poc_64.s
	nasm -f elf64 -o $@ $<

.PHONY: test_32
test_32: poc_32
	./poc_32

poc_32: poc_32.o
	ld -m elf_i386 -o $@ $<

poc_32.o: poc_32.s
	nasm -f elf32 -o $@ $<

.PHONY: clean
clean:
	rm -f poc_64 poc_64.o poc_32 poc_32.o
