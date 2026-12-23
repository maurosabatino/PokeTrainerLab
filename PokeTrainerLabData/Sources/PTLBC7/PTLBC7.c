#include "PTLBC7.h"
#include <string.h>
#define BCDEC_STATIC
#define BCDEC_IMPLEMENTATION
#include "bcdec.h"

int ptl_bc7_rgba(const uint8_t *input, size_t input_size, uint8_t *output, size_t output_size, size_t width, size_t height) {
    if (!input || !output || !width || !height || width > 2048 || height > 2048) return 0;
    size_t bx = (width + 3) / 4, by = (height + 3) / 4;
    if (input_size < bx * by * 16 || output_size != width * height * 4) return 0;
    for (size_t y = 0; y < by; ++y) {
        for (size_t x = 0; x < bx; ++x) {
            uint64_t block[2];
            uint8_t decoded[64];
            memcpy(block, input + (y * bx + x) * 16, 16);
            bcdec_bc7(block, decoded, 16);
            for (size_t dy = 0; dy < 4 && y * 4 + dy < height; ++dy) {
                size_t columns = width - x * 4;
                if (columns > 4) columns = 4;
                memcpy(output + ((height - 1 - y * 4 - dy) * width + x * 4) * 4, decoded + dy * 16, columns * 4);
            }
        }
    }
    return 1;
}
