/*
 * FreeRTOS V202112.00
 * Copyright (C) 2020 Amazon.com, Inc. or its affiliates.  All Rights Reserved.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy of
 * this software and associated documentation files (the "Software"), to deal in
 * the Software without restriction, including without limitation the rights to
 * use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
 * the Software, and to permit persons to whom the Software is furnished to do so,
 * subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
 * FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
 * COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
 * IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
 * CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
 *
 * https://www.FreeRTOS.org
 * https://www.github.com/FreeRTOS
 *
 * 1 tab == 4 spaces!
 */

#ifndef FREERTOS_CONFIG_H
#define FREERTOS_CONFIG_H

/*-----------------------------------------------------------
 * Application specific definitions.
 *
 * These definitions should be adjusted for your particular hardware and
 * application requirements.
 *
 * THESE PARAMETERS ARE DESCRIBED WITHIN THE 'CONFIGURATION' SECTION OF THE
 * FreeRTOS API DOCUMENTATION AVAILABLE ON THE FreeRTOS.org WEB SITE.
 *
 * See http://www.freertos.org/a00110.html.
 *----------------------------------------------------------*/

/* See https://www.freertos.org/Using-FreeRTOS-on-RISC-V.html */

#define USE_UART_PUT_AS_TRACE 1
#define TRACE(x)  do { if (USE_UART_PUT_AS_TRACE) x; } while (0)

// stack size (how many words to allocate) of the demo tasks and the idle task
// 256 words (1 KiB): task_matmul peaks at 520 B (its 336 B frame, the print helpers and a saved
// interrupt context), so configMINIMAL_STACK_SIZE (128 words) overflowed (B6)
#define TASK_STACK_SIZE 256

#define MCAUSE_INT_MASK  0x80000000
#define MCAUSE_CODE_MASK 0x7FFFFFFF

#define MCAUSE_INT_CODE_SOFTWARE 0x3
#define MCAUSE_INT_CODE_TIMER 0x7
#define MCAUSE_INT_CODE_EXTERNAL 0xB

#define MSTATUS 0x300
#define MISA 0x301
#define MIE 0x304
#define MTVEC 0x305
#define MSTATUSH 0x310
#define MEPC 0x341
#define MCAUSE 0x342
#define MIP 0x344

#define MTIMELO (*((volatile unsigned int*)0xFFFF8000))
#define MTIMEHI (*((volatile unsigned int*)0xFFFF8004))
#define MTIMECMPLO (*((volatile unsigned int*)0xFFFF8008))
#define MTIMECMPHI (*((volatile unsigned int*)0xFFFF800C))

#define read_csr(result, csr_num) __asm__ volatile ("csrr %0, %1" : "=r"(result) : "i"(csr_num));
#define write_csr(value, csr_num) __asm__ volatile ("csrw %1, %0" :: "r"(value), "i"(csr_num));
#define set_csr_bits(value, csr_num) __asm__ volatile ("csrs %1, %0" :: "r"(value), "i"(csr_num));
#define clear_csr_bits(value, csr_num) __asm__ volatile ("csrc %1, %0" :: "r"(value), "i"(csr_num));

#define configMTIME_BASE_ADDRESS                    ( 0xFFFF8000 )
#define configMTIMECMP_BASE_ADDRESS                 ( 0xFFFF8008 )

#define configSUPPORT_DYNAMIC_ALLOCATION            0
//#define configTOTAL_HEAP_SIZE                       ( ( size_t ) 64500 )
#define configSUPPORT_STATIC_ALLOCATION             1
#define configUSE_PREEMPTION                        1
#define configUSE_TIME_SLICING                      1
#define configUSE_TICKLESS_IDLE                     0
#define configUSE_IDLE_HOOK                         0
#define configUSE_TICK_HOOK                         0
#define configCPU_CLOCK_HZ                          ( 1000000 )
//#define configCPU_CLOCK_HZ                          ( 10000 ) // useful value for simulation
#define configTICK_RATE_HZ                          ( ( TickType_t ) 100 )
#define configMAX_PRIORITIES                        ( 8 )
#define configMINIMAL_STACK_SIZE                    ( ( unsigned short ) 128 )
#define configMAX_TASK_NAME_LEN                     ( 16 )
#define configUSE_16_BIT_TICKS                      0
#define configIDLE_SHOULD_YIELD                     0
#define configUSE_MUTEXES                           0
#define configQUEUE_REGISTRY_SIZE                   8
#define configCHECK_FOR_STACK_OVERFLOW              2
#define configUSE_RECURSIVE_MUTEXES                 0
#define configUSE_MALLOC_FAILED_HOOK                0
#define configUSE_APPLICATION_TASK_TAG              0
#define configUSE_COUNTING_SEMAPHORES               0
#define configUSE_PORT_OPTIMISED_TASK_SELECTION     1

/* Co-routine definitions. */
#define configUSE_CO_ROUTINES                       0
#define configMAX_CO_ROUTINE_PRIORITIES             ( 0 )

/* Run time and task stats gathering related definitions. */
#define configGENERATE_RUN_TIME_STATS               0
#define configUSE_TRACE_FACILITY                    0
#define configUSE_STATS_FORMATTING_FUNCTIONS        0

/* Software timer definitions. */
#define configUSE_TIMERS                            0
#define configTIMER_TASK_PRIORITY                   ( configMAX_PRIORITIES - 1 )
#define configTIMER_QUEUE_LENGTH                    4
#define configTIMER_TASK_STACK_DEPTH                ( 110 )

/* Task notifications (inter-task communication) definitions. */
#define configUSE_TASK_NOTIFICATIONS                0

/* RISC-V definitions. */
//#define configISR_STACK_SIZE_WORDS                  2048
//#define configISR_STACK_SIZE_WORDS                  configMINIMAL_STACK_SIZE
#define configISR_STACK_SIZE_WORDS                  128

/* Task priorities.  Allow these to be overridden. */
/*
#ifndef uartPRIMARY_PRIORITY
	#define uartPRIMARY_PRIORITY                ( configMAX_PRIORITIES - 3 )
#endif
*/

/* Optional functions - most linkers will remove unused functions anyway. */
#define INCLUDE_vTaskPrioritySet                    0
#define INCLUDE_uxTaskPriorityGet                   0
#define INCLUDE_vTaskDelete                         0
#define INCLUDE_vTaskSuspend                        1
#define INCLUDE_xResumeFromISR                      0
#define INCLUDE_vTaskDelayUntil                     0
#define INCLUDE_vTaskDelay                          1
#define INCLUDE_xTaskGetSchedulerState              0
#define INCLUDE_xTaskGetCurrentTaskHandle           0
#define INCLUDE_uxTaskGetStackHighWaterMark         0
#define INCLUDE_uxTaskGetStackHighWaterMark2        0
#define INCLUDE_xTaskGetIdleTaskHandle              0
#define INCLUDE_eTaskGetState                       0
#define INCLUDE_xEventGroupSetBitFromISR            0
#define INCLUDE_xTimerPendFunctionCall              0
#define INCLUDE_xTaskAbortDelay                     0
#define INCLUDE_xTaskGetHandle                      0
#define INCLUDE_xTaskResumeFromISR                  0

void vAssertCalled(char *, int);
#define configASSERT(x) if((x) == 0) vAssertCalled(__FILE__, __LINE__)

#endif /* FREERTOS_CONFIG_H */
