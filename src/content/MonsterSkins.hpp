#pragma once

#include <string>

namespace Overhaul {
namespace MonsterSkins {
// Render-only indices. Never write these into entity sprites or packets.
constexpr int rat = 0;
constexpr int slime = rat + 2 * 7;
constexpr int skeleton = slime + 5 * 6;
constexpr int shadow = skeleton + 12;
constexpr int count = shadow + 12;

inline std::string path(int slot)
{
	return "game/models/monster_skins/" + std::to_string(slot) + ".vox";
}

inline int& firstModel()
{
	static int index = -1;
	return index;
}

inline int frame(int sprite)
{
	switch ( sprite )
	{
		case 131: return rat;
		case 265: return rat + 1;
		case 189: return slime;
		case 210: return slime + 6;
		case 229: case 1103: case 1107: return skeleton;
		case 481: case 1087: case 1095: return shadow;
	}
	if ( sprite >= 1063 && sprite <= 1074 ) { return rat + 2 + sprite - 1063; }
	if ( sprite >= 1380 && sprite <= 1382 ) { return slime + 12 + (sprite - 1380) * 6; }
	// Each color has a separate idle sprite followed by five consecutive poses.
	int attack = -1;
	if ( sprite >= 1108 && sprite <= 1117 ) { attack = sprite - 1108; }
	if ( sprite >= 1383 && sprite <= 1397 ) { attack = sprite - 1383 + 10; }
	return attack < 0 ? -1 : slime + (attack / 5) * 6 + 1 + attack % 5;
}

inline int radius(int slot)
{
	return slot < 0 ? 0 : (slot >= slime && slot < skeleton ? 6 : 5);
}
}
}