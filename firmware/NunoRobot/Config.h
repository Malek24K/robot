#pragma once
// Select the ACTUAL ESP32 board in Arduino IDE before compiling.
// SDA/SCL default to the selected board's pin definitions, not guessed wiring.
// On a classic ESP32 DevKit these are usually GPIO21/GPIO22; verify your board.
#ifndef NUNO_SDA
#define NUNO_SDA SDA
#endif
#ifndef NUNO_SCL
#define NUNO_SCL SCL
#endif
#define NUNO_OLED_ADDRESS 0x3C
// Set to 1 for an SH1106 128x64 module; leave 0 for SSD1306 128x64.
#define NUNO_USE_SH1106 0
#define NUNO_CLOUD_POLL_MS 15000ULL
#define NUNO_MESSAGE_DISPLAY_MS 8000ULL
#define NUNO_AP_GRACE_MS 600000ULL
#define NUNO_MAX_BODY_BYTES 8192
