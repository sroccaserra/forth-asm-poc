.PHONY: test
test: poc
	./poc

poc: poc.o
	ld -o $@ $<

poc.o: poc.s
	nasm -f elf64 -o $@ $<

.PHONY: clean
clean:
	rm -f poc poc.o
