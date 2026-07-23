#pragma once

#include <cstddef>
#include <cstdint>
#include <string>

struct WinPrinter {
  static bool PrintRaw(const std::string& transport,
                       const std::string& address,
                       const uint8_t* data,
                       size_t len);

 private:
  static bool PrintSpool(const std::string& printer_name,
                         const uint8_t* data,
                         size_t len);
  static bool PrintTcp(const std::string& address, const uint8_t* data, size_t len);
};
