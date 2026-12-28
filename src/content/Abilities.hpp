#pragma once
#include "ContentManager.hpp"

namespace Overhaul
{
struct Effects
{
	int hp = 0;
	int mp = 0;
	int minutes = 0;
};

// HP/MP deltas stack in id order. Ration duration is a replacement.
bool runAbilities(const Package& source, const std::string& event, const std::string& classId,
	int hp, int mp, Effects& out, std::string& error);
bool validateAbilities(const Package& source, std::string& error);
}
