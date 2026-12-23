#ifndef PTLBC7_H
#define PTLBC7_H
#include <stddef.h>
#include <stdint.h>
int ptl_bc7_rgba(const uint8_t *input, size_t input_size, uint8_t *output, size_t output_size, size_t width, size_t height);
#endif
