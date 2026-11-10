#include "util.h"

void printresult(char *op,
                 int num1, int num2, int result,
                 unsigned int num1_u, unsigned int num2_u, unsigned int result_u)
{
    // signed output
    putstring("int int int\r\n");
    putnumbersigned(num1);
    putstring(op);
    putnumbersigned(num2);
    putstring(" = ");
    putnumbersigned(result);
    putstring("\r\n");

    // unsigned output
    putstring("uint uint uint\r\n");
    putnumber(num1_u);
    putstring(op);
    putnumber(num2_u);
    putstring(" = ");
    putnumber(result_u);
    putstring("\r\n");
}

void printresultlong(char *op,
                     long long num1, long long num2, long long result,
                     unsigned long long num1_u, unsigned long long num2_u, unsigned long long result_u)
{
    // signed output
    putstring("llong llong llong\r\n");
    putnumbersigned(num1);
    putstring(op);
    putnumbersigned(num2);
    putstring(" = ");
    putnumbersigned(result);
    putstring("\r\n");

    // unsigned output
    putstring("ullong ullong ullong\r\n");
    putnumber(num1_u);
    putstring(op);
    putnumber(num2_u);
    putstring(" = ");
    putnumber(result_u);
    putstring("\r\n");
}

void printresultlongmixed(char *op,
                          unsigned long long num1_u, long long num2, unsigned long long result_u,
                          long long num1, unsigned long long num2_u, long long result)
{
    // signed output
    putstring("ullong llong ullong\r\n");
    putnumber(num1_u);
    putstring(op);
    putnumbersigned(num2);
    putstring(" = ");
    putnumber(result_u);
    putstring("\r\n");

    // unsigned output
    putstring("llong ullong llong\r\n");
    putnumbersigned(num1);
    putstring(op);
    putnumber(num2_u);
    putstring(" = ");
    putnumbersigned(result);
    putstring("\r\n");
}

int main(int argc, char* argv[])
{
    // 3**19
    int big = -1162261467;
    unsigned int big_u = 1162261467;
    // number to potentiate
    int base = -3;
    unsigned base_u = 3;
    // max power to calculate
    int max_power = 20;
    unsigned int max_power_u = 20;
    int i, j;
    int power, quotient, remainder;
    // long long power variable, signed times unsigned power variable
    long long power_ll, power_ll_su;
    // unsigned long long power variable, unsigned times signed power variable
    unsigned long long power_ll_u, power_ll_us;
    unsigned int power_u, quotient_u, remainder_u;

    putstring("hello from powers\r\n");

    // calculate powers from base**1 to base**(max_power - 1)
    for (i = 1; i < max_power; i++) {
        power = base;
        power_u = base_u;
        power_ll = (long long) base;
        power_ll_su = (long long) base;
        power_ll_u = (unsigned long long) base_u;
        power_ll_us = (unsigned long long) base_u;

        // calculate power using multiplication
        for (j = i; j > 1; j--) {
            power *= base;
            power_u *= base_u;
            power_ll *= base;
            power_ll_u *= base;
            power_ll_su *= base_u;
            power_ll_us *= base;
        }

        // print result
        printresult("**", base, i, power, base_u, i, power_u);
        printresultlong     ("**", base,   i, power_ll,    base_u, i, power_ll_u);
        printresultlongmixed("**", base_u, i, power_ll_su, base,   i, power_ll_us);

        // calculate quotient
        quotient = big / power;
        quotient_u = big_u / power_u;
        printresult(" / ", big, power, quotient, big_u, power_u, quotient_u);


        // calculate remainder
        remainder = big % power;
        remainder_u = big_u % power_u;
        printresult(" % ", big, power, remainder, big_u, power_u, remainder_u);
    }

    return 0;
}
