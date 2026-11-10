// inspired by: https://github.com/riscv-software-src/riscv-tests/tree/master/benchmarks/mt-matmul
#include "util.h"

#pragma GCC optimize ("unroll-loops")

#define ROWCOL_SIZE 8
#define DIM_SIZE 16 

typedef int data_t;

static data_t input1_data[ROWCOL_SIZE][ROWCOL_SIZE] = 
{
    0, 0, 0, 0, 0, 0, 0, 0,
    1, 1, 1, 1, 1, 1, 1, 1,
    2, 2, 2, 2, 2, 2, 2, 2,
    3, 3, 3, 3, 3, 3, 3, 3,
    4, 4, 4, 4, 4, 4, 4, 4,
    5, 5, 5, 5, 5, 5, 5, 5,
    6, 6, 6, 6, 6, 6, 6, 6,
    7, 7, 7, 7, 7, 7, 7, 7,
};

static data_t input2_data[ROWCOL_SIZE][ROWCOL_SIZE] = 
{
    0, 1, 2, 3, 4, 5, 6, 7,
    0, 1, 2, 3, 4, 5, 6, 7,
    0, 1, 2, 3, 4, 5, 6, 7,
    0, 1, 2, 3, 4, 5, 6, 7,
    0, 1, 2, 3, 4, 5, 6, 7,
    0, 1, 2, 3, 4, 5, 6, 7,
    0, 1, 2, 3, 4, 5, 6, 7,
    0, 1, 2, 3, 4, 5, 6, 7,
};

static data_t verify_data[ROWCOL_SIZE][ROWCOL_SIZE] = 
{
    0,  0,   0,   0,   0,   0,   0,   0, 
    0,  8,  16,  24,  32,  40,  48,  56, 
    0, 16,  32,  48,  64,  80,  96, 112, 
    0, 24,  48,  72,  96, 120, 144, 168, 
    0, 32,  64,  96, 128, 160, 192, 224, 
    0, 40,  80, 120, 160, 200, 240, 280, 
    0, 48,  96, 144, 192, 240, 288, 336, 
    0, 56, 112, 168, 224, 280, 336, 392, 
};

void matmul(const data_t A[ROWCOL_SIZE][ROWCOL_SIZE], const data_t B[ROWCOL_SIZE][ROWCOL_SIZE], data_t C[ROWCOL_SIZE][ROWCOL_SIZE])
{
    int row, col, k;

    for (row = 0; row < ROWCOL_SIZE; row++) {
        for (col = 0; col < ROWCOL_SIZE; col++) {
            data_t sum = 0;
            for (k = 0; k < ROWCOL_SIZE; k++) {
                sum += A[row][k] * B[k][col];
            }
            C[row][col] = sum;
        }
    }
}

int verify(const int length, const data_t results_data[], const data_t verify_data[])
{
    int wrong = 0;

    for (int i = 0; i < length; i++)
        if (results_data[i] != verify_data[i])
            ++wrong;

    return wrong;
}

int main(int argc, char *argv[])
{
    // store results
    static data_t results_data[ROWCOL_SIZE][ROWCOL_SIZE];

    // calculate everything
    matmul(input1_data, input2_data, results_data);;

    for (int row = 0; row < ROWCOL_SIZE; row++) {
        for (int col = 0; col < ROWCOL_SIZE; col++) {
            putstring("results_data[row][col]: ");
            putnumbersigned(results_data[row][col]);
            putstring("\r\n");
            putstring("verify_data[row][col]: ");
            putnumbersigned(verify_data[row][col]);
            putstring("\r\n");
        }
    }

    int res = verify(ROWCOL_SIZE*ROWCOL_SIZE, &(results_data[0][0]), &(verify_data[0][0]));

    putstring("exit code ");
    putnumbersigned(res);

    return res;
}
