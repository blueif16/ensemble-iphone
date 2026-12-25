// The encryption of the phone's page for the iPhone app (ios/Noise/src/lib.rs). One connection is one line. The app asks for a buffer with
// `noise_room`, writes into it, calls, and reads the result from the same buffer. Every function gives a length, or -1 when it didn't work.
#pragma once
#include <stddef.h>
#include <stdint.h>

void *noise_line(void);
void noise_end(void *line);
uint8_t *noise_room(void *line, size_t len);

// A conversation (`why` 2: with a computer, through the workspace).
int32_t noise_begin(void *line, int32_t why);
int32_t noise_finish(void *line, size_t len);
int32_t noise_seal(void *line, size_t len);
int32_t noise_open(void *line, size_t len);

// The public half of a sealing key, and a letter to this device.
int32_t noise_public(void *line);
int32_t noise_letter(void *line, size_t len);

// The exchange behind a number, and the squares of a code.
int32_t noise_number(void *line);
int32_t noise_agree(void *line, size_t len);
int32_t noise_squares(void *line, size_t len);
