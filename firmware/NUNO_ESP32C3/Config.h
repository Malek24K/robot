#pragma once

// ESP32-C3 SuperMini, 4 MB flash; external 3.3 V digital touch module.
constexpr int OLED_SDA = 6;
constexpr int OLED_SCL = 7;
constexpr int HEAD_TOUCH_PIN = 4; // OUT/SIG from external touch module
constexpr int TOUCH_ACTIVE_LEVEL = 1; // 1=active HIGH (default), 0=active LOW
constexpr int POWER_BUTTON_PIN = 3; // momentary button to GND; 10k pull-up to 3V3
constexpr int OLED_WIDTH = 128;
constexpr int OLED_HEIGHT = 64;
constexpr int OLED_STATUS_HEIGHT = 16; // physical yellow band
constexpr int OLED_CONTENT_TOP = 20; // four dark rows separate the blue content
constexpr int OLED_CONTENT_HEIGHT = 42; // rows 20..61, two dark rows below
constexpr unsigned OLED_FRAME_MS = 50;
// Setup AP is intentionally open. Credentials use protocomm Security 1 + OLED PoP.
constexpr uint16_t SETUP_PORT = 8080;
constexpr unsigned TOUCH_DEBOUNCE_MS = 65;
constexpr unsigned DOUBLE_TAP_MS = 350;
constexpr unsigned HOLD_TO_SLEEP_MS = 3000;
constexpr unsigned DEFAULT_FOCUS_MINUTES = 25;
constexpr unsigned DEFAULT_BREAK_MINUTES = 5;
constexpr unsigned MAX_ROUTINES = 6;
constexpr unsigned MAX_JSON_BODY = 10000;
constexpr char FIRMWARE_VERSION[] = "1.4.0";

static_assert(TOUCH_ACTIVE_LEVEL == 0 || TOUCH_ACTIVE_LEVEL == 1, "Digital touch level must be 0 or 1");
static_assert(HEAD_TOUCH_PIN >= 0 && HEAD_TOUCH_PIN <= 5 && POWER_BUTTON_PIN >= 0 && POWER_BUTTON_PIN <= 5, "C3 deep-sleep wake pins must be GPIO0..5");
static_assert(HEAD_TOUCH_PIN != POWER_BUTTON_PIN && OLED_SDA != OLED_SCL && OLED_SDA != HEAD_TOUCH_PIN && OLED_SCL != HEAD_TOUCH_PIN && OLED_SDA != POWER_BUTTON_PIN && OLED_SCL != POWER_BUTTON_PIN, "GPIO assignments must be distinct");

// GPIO5 drives a 3.3V-compatible buzzer MODULE input or a transistor base,
// not an unknown-current bare buzzer. See WIRING_AND_POWER_AR.md.
constexpr int BUZZER_PIN = 5;
constexpr bool BUZZER_ACTIVE_DEFAULT = false; // false=passive piezo PWM; true=active on/off
constexpr unsigned CPU_MHZ = 80;
constexpr unsigned NETWORK_GRACE_MS = 120000;
constexpr unsigned CLOUD_POLL_MS = 15000;
constexpr unsigned CLOUD_MAX_BACKOFF_MS = 300000;
static_assert(BUZZER_PIN!=OLED_SDA && BUZZER_PIN!=OLED_SCL && BUZZER_PIN!=HEAD_TOUCH_PIN && BUZZER_PIN!=POWER_BUTTON_PIN,"Buzzer pin conflict");
