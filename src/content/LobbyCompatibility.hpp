#pragma once

#include <cstring>
#include <string>

namespace Overhaul
{
namespace Lobby
{
// A separate lobby version keeps stock clients from exchanging extended class IDs.
// The game's display and save versions remain unchanged.
constexpr int versionOffset = 48;
constexpr int protocolOffset = 69;
constexpr unsigned char protocol = 3;
constexpr int digestBytes = 64;
constexpr int joinSize = protocolOffset + 1 + digestBytes;

inline bool validDigest(const std::string& digest)
{
	return digest.size() == digestBytes && digest.find_first_not_of("0123456789ABCDEF") == std::string::npos;
}

inline bool write(unsigned char* data, int capacity, const char* version, const std::string& digest)
{
	if ( capacity < joinSize || std::strlen(version) != 6 ) { return false; }
	std::memcpy(data + versionOffset, version, 6);
	data[versionOffset + 6] = 'T';
	data[versionOffset + 7] = 0;
	data[protocolOffset] = protocol;
	// An enabled package without a launcher digest must never match the base profile.
	std::memset(data + protocolOffset + 1, 0, digestBytes);
	if ( validDigest(digest) ) { std::memcpy(data + protocolOffset + 1, digest.data(), digestBytes); }
	return true;
}

inline bool matches(const unsigned char* data, int length, const char* version, const std::string& digest)
{
	unsigned char expected[joinSize] = {};
	return length == joinSize && validDigest(digest) && write(expected, joinSize, version, digest)
		&& std::memcmp(data + versionOffset, expected + versionOffset, 8) == 0
		&& std::memcmp(data + protocolOffset, expected + protocolOffset, 1 + digestBytes) == 0;
}
}
}
