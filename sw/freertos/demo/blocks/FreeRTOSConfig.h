// Kernel configuration of the game (https://www.freertos.org/a00110.html). Only what the game uses is on.
#ifndef FREERTOS_CONFIG_H
#define FREERTOS_CONFIG_H

#define configMTIME_BASE_ADDRESS                0xFFFF8000
#define configMTIMECMP_BASE_ADDRESS             0xFFFF8008
#define configCPU_CLOCK_HZ                      1000000  // of mtime, which counts microseconds
#define configTICK_RATE_HZ                      ((TickType_t)100)

#define configSUPPORT_DYNAMIC_ALLOCATION        0
#define configSUPPORT_STATIC_ALLOCATION         1
#define configUSE_PREEMPTION                    1
#define configUSE_TIME_SLICING                  0
#define configUSE_IDLE_HOOK                     0
#define configUSE_TICK_HOOK                     0
#define configMAX_PRIORITIES                    3
#define configUSE_PORT_OPTIMISED_TASK_SELECTION 0
#define configMINIMAL_STACK_SIZE                128      // words, the idle task
#define configISR_STACK_SIZE_WORDS              128
#define configCHECK_FOR_STACK_OVERFLOW          2
#define configMAX_TASK_NAME_LEN                 8
#define configUSE_16_BIT_TICKS                  0
#define configUSE_MUTEXES                       0
#define configUSE_TASK_NOTIFICATIONS            0
#define configUSE_TIMERS                        0
#define configUSE_CO_ROUTINES                   0
#define configUSE_TRACE_FACILITY                0

#define INCLUDE_vTaskSuspend                    1        // lets portMAX_DELAY wait for ever
#define INCLUDE_vTaskDelayUntil                 1
#define INCLUDE_vTaskDelay                      1

void assert_failed(const char *file, int line);
#define configASSERT(x) do { if (!(x)) assert_failed(__FILE__, __LINE__); } while (0)

#endif
