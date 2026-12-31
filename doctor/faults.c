#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>

int32_t doctor_use_after_free(void) {
  int32_t *volatile value = malloc(sizeof *value);
  *value = 7;
  free(value);
  return *value;
}

int32_t doctor_overflow(int32_t index) {
  int32_t *volatile values = malloc(4 * sizeof *values);
  values[index] = 7;
  int32_t const result = values[index];
  free(values);
  return result;
}

static int32_t shared_counter;

static void *count(void *unused) {
  (void)unused;
  for (int32_t step = 0; step < 100000; step++) shared_counter += 1;
  return NULL;
}

int32_t doctor_data_race(void) {
  pthread_t first;
  pthread_t second;
  pthread_create(&first, NULL, count, NULL);
  pthread_create(&second, NULL, count, NULL);
  pthread_join(first, NULL);
  pthread_join(second, NULL);
  return shared_counter;
}
