#pragma once
// TortoiseCamera SHA-256 executable fingerprint via Windows CNG (bcrypt.lib) (MIT)

#include <windows.h>
#include <bcrypt.h>
#include <cstdio>
#include <string>
#include <vector>

namespace tc {

inline bool ComputeFileSha256Hex(const wchar_t* path, std::string& outHex) {
    outHex.clear();
    HANDLE hFile = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                               nullptr, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (hFile == INVALID_HANDLE_VALUE) return false;

    BCRYPT_ALG_HANDLE hAlg = nullptr;
    BCRYPT_HASH_HANDLE hHash = nullptr;
    bool ok = false;

    if (BCryptOpenAlgorithmProvider(&hAlg, BCRYPT_SHA256_ALGORITHM, nullptr, 0) == 0) {
        DWORD objLen = 0, cb = 0, hashLen = 0;
        if (BCryptGetProperty(hAlg, BCRYPT_OBJECT_LENGTH, reinterpret_cast<PUCHAR>(&objLen), sizeof(objLen), &cb, 0) == 0 &&
            BCryptGetProperty(hAlg, BCRYPT_HASH_LENGTH, reinterpret_cast<PUCHAR>(&hashLen), sizeof(hashLen), &cb, 0) == 0 &&
            hashLen == 32) {
            std::vector<UCHAR> obj(objLen);
            std::vector<UCHAR> hash(hashLen);
            if (BCryptCreateHash(hAlg, &hHash, obj.data(), objLen, nullptr, 0, 0) == 0) {
                std::vector<UCHAR> buf(65536);
                DWORD bytesRead = 0;
                bool readOk = true;
                while (ReadFile(hFile, buf.data(), static_cast<DWORD>(buf.size()), &bytesRead, nullptr)) {
                    if (bytesRead == 0) break;
                    if (BCryptHashData(hHash, buf.data(), bytesRead, 0) != 0) {
                        readOk = false;
                        break;
                    }
                }
                if (readOk && BCryptFinishHash(hHash, hash.data(), hashLen, 0) == 0) {
                    char hex[65] = {};
                    for (size_t i = 0; i < 32; ++i) {
                        sprintf_s(hex + i * 2, 3, "%02x", hash[i]);
                    }
                    outHex.assign(hex, 64);
                    ok = true;
                }
                BCryptDestroyHash(hHash);
            }
        }
        BCryptCloseAlgorithmProvider(hAlg, 0);
    }

    CloseHandle(hFile);
    return ok;
}

} // namespace tc
