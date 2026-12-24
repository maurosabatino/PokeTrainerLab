#ifndef PTL_LZMA_H
#define PTL_LZMA_H
#include <stddef.h>
#include <stdint.h>
/* UnityFS LZMA1 block: five property bytes, then raw LZMA payload. */
int ptl_lzma_decode(const uint8_t *input, size_t input_size, uint8_t *output, size_t output_size);
#endif
