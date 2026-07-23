#include "win_printer.h"

#include <windows.h>
#include <winspool.h>
#include <winsock2.h>
#include <ws2tcpip.h>

#pragma comment(lib, "winspool.lib")
#pragma comment(lib, "ws2_32.lib")

bool WinPrinter::PrintRaw(const std::string& transport,
                          const std::string& address,
                          const uint8_t* data,
                          size_t len) {
  if (transport == "tcpIp") {
    return PrintTcp(address, data, len);
  }
  return PrintSpool(address.empty() ? "Generic / Text Only" : address, data, len);
}

bool WinPrinter::PrintSpool(const std::string& printer_name,
                            const uint8_t* data,
                            size_t len) {
  HANDLE printer = nullptr;
  PRINTER_DEFAULTSW defaults = {nullptr, nullptr, PRINTER_ACCESS_USE};
  std::wstring wide_name(printer_name.begin(), printer_name.end());
  if (!OpenPrinterW(wide_name.data(), &printer, &defaults)) {
    return false;
  }

  DOC_INFO_1W doc_info = {(LPWSTR)L"ESC/POS Ticket", nullptr, (LPWSTR)L"RAW"};
  if (!StartDocPrinterW(printer, 1, reinterpret_cast<LPBYTE>(&doc_info))) {
    ClosePrinter(printer);
    return false;
  }

  StartPagePrinter(printer);
  DWORD written = 0;
  const BOOL ok = WritePrinter(printer, const_cast<uint8_t*>(data), static_cast<DWORD>(len), &written);
  EndPagePrinter(printer);
  EndDocPrinter(printer);
  ClosePrinter(printer);
  return ok && written == len;
}

bool WinPrinter::PrintTcp(const std::string& address, const uint8_t* data, size_t len) {
  WSADATA wsa_data;
  if (WSAStartup(MAKEWORD(2, 2), &wsa_data) != 0) {
    return false;
  }

  const auto colon = address.rfind(':');
  const std::string host = colon == std::string::npos ? address : address.substr(0, colon);
  const std::string port = colon == std::string::npos ? "9100" : address.substr(colon + 1);

  addrinfo hints{};
  hints.ai_family = AF_INET;
  hints.ai_socktype = SOCK_STREAM;
  addrinfo* result = nullptr;
  if (getaddrinfo(host.c_str(), port.c_str(), &hints, &result) != 0) {
    WSACleanup();
    return false;
  }

  SOCKET socket_handle = socket(result->ai_family, result->ai_socktype, result->ai_protocol);
  if (socket_handle == INVALID_SOCKET ||
      connect(socket_handle, result->ai_addr, static_cast<int>(result->ai_addrlen)) == SOCKET_ERROR) {
    if (socket_handle != INVALID_SOCKET) {
      closesocket(socket_handle);
    }
    freeaddrinfo(result);
    WSACleanup();
    return false;
  }

  const int sent = send(socket_handle, reinterpret_cast<const char*>(data), static_cast<int>(len), 0);
  closesocket(socket_handle);
  freeaddrinfo(result);
  WSACleanup();
  return sent == static_cast<int>(len);
}
