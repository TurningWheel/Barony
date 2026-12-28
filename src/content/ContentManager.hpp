#pragma once

#include <map>
#include <set>
#include <string>

namespace Overhaul
{
struct CaptainSettings
{
	int rally_cost = 20;
	int rally_seconds = 10;
	int rally_ac = 3;
	int rally_mp_interval = 2;
	int presence_divisor = 8;
	int hp = 30;
	int mp = 20;
	int str = 1;
	int dex = 1;
	int con = 0;
	int intelligence = -2;
	int per = -1;
	int cha = 1;
	int leadership = 40;
	int ranged = 25;
	int sword = 25;
	int polearm = 50;
	int shield = 25;
	int unarmed = 10;
	int bread = 1;
	int fish = 1;
	std::string weapon = "steel_halberd";
	std::string offhand = "bronze_shield";
	std::string helm = "leather_helm";
	std::string armor = "iron_breastpiece";
	std::string boots = "leather_boots";
};

struct CookSettings
{
	int hp = 30;
	int mp = 20;
	int str = 0;
	int dex = 0;
	int con = 1;
	int intelligence = 1;
	int per = 0;
	int cha = 0;
	int alchemy = 50;
	int lore = 20;
	int unarmed = 10;
	int pans = 1;
	int food_scrolls = 3;
	int fruit_juice = 2;
	int rations = 2;
	int torches = 2;
	int duration = 4;
	int double_percent = 5;
};

struct Ability
{
	std::string event, target, script, data;
	int power = 0;
};

struct Package
{
	// All paths are package-relative with forward slashes. Lookups never open arbitrary paths.
	std::set<std::string> files;
	std::map<std::string, std::string> definitionKeys;
	std::map<std::string, std::string> patches;
	std::set<std::string> nativeAbilities;
	const std::string* findData(const std::string& reference) const;

	// A definition is indexed by category/id, independent of organizational subfolders.
	std::map<std::string, std::string> definitions;
	std::map<std::string, std::string> scripts;
	std::map<std::string, Ability> abilities;
	std::string root;
	std::string digest = std::string(64, '0');
	CaptainSettings captain;
	CookSettings cook;
	int mappingBase = 16;
	int mappingBonus = 8;
};

// Published only after the entire package validates. No disk reads during class selection.
const Package& package();
bool mount(const std::string& root, std::string& error);
bool isPackagePath(const std::string& path);
}
