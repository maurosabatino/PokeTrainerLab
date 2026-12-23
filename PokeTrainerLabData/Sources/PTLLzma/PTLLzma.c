#include "PTLLzma.h"
#include "LzmaDec.h"
#include <stdlib.h>
static void *ptl_alloc(ISzAllocPtr p, size_t size) {
    (void)p;
    return size <= 32u * 1024u * 1024u ? malloc(size) : NULL;
}
static void ptl_free(ISzAllocPtr p, void *address) {
    (void)p; free(address);
}
int ptl_lzma_decode(const uint8_t *input, size_t input_size, uint8_t *output, size_t output_size) {
    if (!input || input_size <= 5 || !output || !output_size || output_size > 32u * 1024u * 1024u) return 0;
    uint32_t dict = (uint32_t)input[1] | (uint32_t)input[2] << 8 | (uint32_t)input[3] << 16 | (uint32_t)input[4] << 24;
    if (dict > 32u * 1024u * 1024u) return 0;
    ISzAlloc alloc = { ptl_alloc, ptl_free };
    SizeT decoded = output_size, consumed = input_size - 5;
    ELzmaStatus status;
    SRes result = LzmaDecode(output, &decoded, input + 5, &consumed, input, 5, LZMA_FINISH_END, &status, &alloc);
    return result == SZ_OK && decoded == output_size &&
           (status == LZMA_STATUS_FINISHED_WITH_MARK || status == LZMA_STATUS_MAYBE_FINISHED_WITHOUT_MARK);
}
