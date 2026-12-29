include ../toolchain.mk
PREFIX=$(RISCV_PREFIX:%-=%)

AS=${PREFIX}-as
CC=${PREFIX}-gcc $(ARCH_FLAGS) $(CSTD)
LD=${PREFIX}-gcc $(ARCH_FLAGS) -nostartfiles -Wl,-N,-e,_start,-Ttext=0x40000000,--section-start,.rodata=4
AR=${PREFIX}-ar
OBJCOPY=${PREFIX}-objcopy

CFLAGS=-O0 -save-temps
#CFLAGS=-O2

# object files are automatically compiled as needed using an implicit target rule:
# $(CC) $(CPPFLAGS) $(CFLAGS) -c
# https://www.gnu.org/software/make/manual/html_node/Catalogue-of-Rules.html#Catalogue-of-Rules

all: helloworld md5

additional: sort multiply towers powers matmul primesieve time mtime inttest intsim vecinttest buttons oledtest

helloworld: helloworld.imem.mif helloworld.dmem.mif
md5: md5.imem.mif md5.dmem.mif
sort: sort.imem.mif sort.dmem.mif
multiply: multiply.imem.mif multiply.dmem.mif
towers: towers.imem.mif towers.dmem.mif
powers: powers.imem.mif powers.dmem.mif
matmul: matmul.imem.mif matmul.dmem.mif
primesieve: primesieve.imem.mif primesieve.dmem.mif
time: time.imem.mif time.dmem.mif
mtime: mtime.imem.mif mtime.dmem.mif
inttest: inttest.imem.mif inttest.dmem.mif
intsim: intsim.imem.mif intsim.dmem.mif
vecinttest: vecinttest.imem.mif vecinttest.dmem.mif
buttons: buttons.imem.mif buttons.dmem.mif
oledtest: oledtest.imem.mif oledtest.dmem.mif

helloworld.elf: libc.a crt0.o helloworld.o
	${LD} $^ -L. -lc -o $@

md5.elf: libc.a crt0.o md5.o md5main.o
	${LD} $^ -L. -lc -o $@

sort.elf: libc.a crt0.o sort.o
	${LD} $^ -L. -lc -o $@

multiply.elf: libc.a crt0.o multiply.o
	${LD} $^ -L. -lc -o $@

towers.elf: libc.a crt0.o towers.o
	${LD} $^ -L. -lc -o $@

powers.elf: libc.a crt0.o powers.o
	${LD} $^ -L. -lc -o $@

matmul.elf: libc.a crt0.o matmul.o
	${LD} $^ -L. -lc -o $@

primesieve.elf: libc.a crt0.o primesieve.o
	${LD} $^ -L. -lc -o $@

time.elf: libc.a crt0.o time.o
	${LD} $^ -L. -lc -o $@

mtime.elf: libc.a crt0.o mtime.o
	${LD} $^ -L. -lc -o $@

inttest.elf: libc.a crt0.o inttest.o
	${LD} $^ -L. -lc -o $@

vecinttest.elf: libc.a crt0.o vecinttest.o
	${LD} $^ -L. -lc -o $@

intsim.elf: libc.a crt0.o intsim.o
	${LD} $^ -L. -lc -o $@

%.elf: libc.a crt0.o  %.o
	${LD} $^ -L. -lc -o $@

lib: libc.a

libc.a: util.o
	${AR} rc $@ $^

%.imem.hex: %.elf
	${OBJCOPY} -j .text -O ihex $< $@

%.dmem.hex: %.elf
	${OBJCOPY} -R .text -O ihex $< $@

%.mif: %.hex
	./hex2mif.pl < $< > $@

clean:
	rm -rf libc.a *.s *.o *.i *.elf *.hex *.mif

.PRECIOUS: %.o
.PHONY: all lib helloworld md5
.PHONY: additional sort multiply towers powers matmul primesieve time mtime inttest intsim vecinttest buttons oledtest
