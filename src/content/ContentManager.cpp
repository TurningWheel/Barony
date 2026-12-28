#include "ContentManager.hpp"

#include "Abilities.hpp"
#include "ClassNames.hpp"
#include "MonsterSkins.hpp"
#include <algorithm>
#include <cstdlib>
#include <memory>
#include <set>
#include <utility>
#include <physfs.h>
#include <rapidjson/document.h>

namespace Overhaul
{
namespace
{
Package active;

bool readBytes(const std::string& path, std::string& bytes, std::string& error)
{
	std::unique_ptr<PHYSFS_File, decltype(&PHYSFS_close)> file(PHYSFS_openRead(path.c_str()), PHYSFS_close);
	if ( !file )
	{
		error = path + " is missing or unreadable";
		return false;
	}
	const auto length = PHYSFS_fileLength(file.get());
	if ( length <= 0 || length >= 65536 )
	{
		error = path + " must be 1 to 65535 bytes";
		return false;
	}
	bytes.assign(static_cast<size_t>(length), '\0');
	if ( PHYSFS_readBytes(file.get(), &bytes[0], length) != length
		|| bytes.find('\0') != std::string::npos )
	{
		error = path + " invalid text file";
		return false;
	}
	return true;
}

bool validKeys(const rapidjson::Value& value, int depth)
{
	if ( depth > 32 ) { return false; }
	if ( value.IsArray() )
	{
		for ( const auto& item : value.GetArray() )
		{
			if ( !validKeys(item, depth + 1) ) { return false; }
		}
	}
	else if ( value.IsObject() )
	{
		std::set<std::string> keys;
		for ( const auto& item : value.GetObject() )
		{
			const std::string key = item.name.GetString();
			if ( key.size() != item.name.GetStringLength() || !keys.insert(key).second
				|| !validKeys(item.value, depth + 1) ) { return false; }
		}
	}
	return true;
}

bool readObject(const std::string& path, rapidjson::Document& doc, std::string& error, std::string* raw = nullptr)
{
	std::string bytes;
	if ( !readBytes(path, bytes, error) ) { return false; }
	if ( doc.Parse<rapidjson::kParseValidateEncodingFlag | rapidjson::kParseIterativeFlag>(bytes.c_str()).HasParseError()
		|| !doc.IsObject() || !validKeys(doc, 0) )
	{
		error = path + " invalid JSON, duplicate key or depth over 32 at byte " + std::to_string(doc.GetErrorOffset());
		return false;
	}
	if ( raw ) { *raw = std::move(bytes); }
	return true;
}

bool versionOne(const rapidjson::Document& doc)
{
	return doc.HasMember("version") && doc["version"].IsInt() && doc["version"].GetInt() == 1;
}

// Count the fields actually consumed so adding a setting never requires updating a magic count.
class Fields
{
	const rapidjson::Document& doc;
	std::string& error;
	size_t consumed;
public:
	Fields(const rapidjson::Document& doc, std::string& error, size_t metadata = 2)
		: doc(doc), error(error), consumed(metadata) {}

	void integer(const char* key, int& value, int low, int high, bool optional = false)
	{
		if ( !error.empty() || (optional && !doc.HasMember(key)) ) { return; }
		if ( !doc.HasMember(key) || !doc[key].IsInt()
			|| doc[key].GetInt() < low || doc[key].GetInt() > high )
		{
			error = std::string(key) + " must be an integer from " + std::to_string(low) + " to " + std::to_string(high);
			return;
		}
		value = doc[key].GetInt();
		++consumed;
	}

	void choice(const char* key, std::string& value, const char* first, const char* second)
	{
		if ( !error.empty() ) { return; }
		if ( !doc.HasMember(key) || (doc[key] != first && doc[key] != second) )
		{
			error = std::string(key) + " must be " + first + " or " + second;
			return;
		}
		value = doc[key].GetString();
		++consumed;
	}

	bool complete()
	{
		if ( error.empty() && doc.MemberCount() != consumed ) { error = "unexpected property"; }
		return error.empty();
	}
};

bool readCaptainSettings(const rapidjson::Document& doc, CaptainSettings& settings, std::string& error)
{
	Fields fields(doc, error);
	fields.integer("captain_hp", settings.hp, 1, 999);
	fields.integer("captain_mp", settings.mp, 0, 999);
	fields.integer("captain_str", settings.str, -10, 10);
	fields.integer("captain_dex", settings.dex, -10, 10);
	fields.integer("captain_con", settings.con, -10, 10);
	fields.integer("captain_intelligence", settings.intelligence, -10, 10);
	fields.integer("captain_per", settings.per, -10, 10);
	fields.integer("captain_cha", settings.cha, -10, 10);
	fields.integer("captain_leadership", settings.leadership, 0, 100);
	fields.integer("captain_ranged", settings.ranged, 0, 100);
	fields.integer("captain_sword", settings.sword, 0, 100);
	fields.integer("captain_polearm", settings.polearm, 0, 100);
	fields.integer("captain_shield", settings.shield, 0, 100);
	fields.integer("captain_unarmed", settings.unarmed, 0, 100);
	fields.integer("captain_bread", settings.bread, 0, 100);
	fields.integer("captain_fish", settings.fish, 0, 100);
	fields.choice("captain_weapon", settings.weapon, "steel_halberd", "iron_spear");
	fields.choice("captain_offhand", settings.offhand, "bronze_shield", "steel_shield");
	fields.choice("captain_helm", settings.helm, "leather_helm", "iron_helm");
	fields.choice("captain_armor", settings.armor, "iron_breastpiece", "leather_breastpiece");
	fields.choice("captain_boots", settings.boots, "leather_boots", "iron_boots");
	return fields.complete();
}

bool readCookSettings(const rapidjson::Document& doc, CookSettings& settings, std::string& error)
{
	Fields fields(doc, error);
	fields.integer("cook_hp", settings.hp, 1, 999);
	fields.integer("cook_mp", settings.mp, 0, 999);
	fields.integer("cook_str", settings.str, -10, 10);
	fields.integer("cook_dex", settings.dex, -10, 10);
	fields.integer("cook_con", settings.con, -10, 10);
	fields.integer("cook_intelligence", settings.intelligence, -10, 10);
	fields.integer("cook_per", settings.per, -10, 10);
	fields.integer("cook_cha", settings.cha, -10, 10);
	fields.integer("cook_alchemy", settings.alchemy, 0, 100);
	fields.integer("cook_lore", settings.lore, 0, 100);
	fields.integer("cook_unarmed", settings.unarmed, 0, 100);
	fields.integer("cook_pans", settings.pans, 0, 100);
	fields.integer("cook_food_scrolls", settings.food_scrolls, 0, 100);
	fields.integer("cook_fruit_juice", settings.fruit_juice, 0, 100);
	fields.integer("cook_rations", settings.rations, 1, 4);
	fields.integer("cook_torches", settings.torches, 1, 4);
	return fields.complete();
}

bool identifier(const std::string& name)
{
	return !name.empty() && name.front() >= 'a' && name.front() <= 'z'
		&& name.find_first_not_of("abcdefghijklmnopqrstuvwxyz0123456789_") == std::string::npos;
}

bool readAbility(const rapidjson::Document& doc, Ability& ability, std::string& error)
{
	auto stringField = [&](const char* name, std::string& value) {
		if ( !doc.HasMember(name) || !doc[name].IsString() || !doc[name].GetStringLength() ) { return false; }
		value.assign(doc[name].GetString(), doc[name].GetStringLength());
		return true;
	};
	const bool data = doc.HasMember("data");
	if ( !stringField("event", ability.event) || !stringField("class", ability.target)
		|| !stringField("script", ability.script) || ability.script.find("lua/abilities/") != 0
		|| (data && !stringField("data", ability.data))
		|| (ability.event != "class_start" && ability.event != "ration_buff" && ability.event != "rally_cast")
		|| (ability.event == "rally_cast" && ability.target != "captain" && ability.target != "all")
		|| (ability.target != "all" && std::find(playerClassInternalNames.begin(), playerClassInternalNames.end(),
			"class_" + ability.target) == playerClassInternalNames.end()) )
	{
		error = "invalid event, class, script or data";
		return false;
	}
	Fields fields(doc, error, data ? 6 : 5);
	fields.integer("power", ability.power, 0, 100);
	return fields.complete();
}

bool readDefinition(const std::string& path, const std::string& category, const std::string& id,
	Package& result, std::string& error)
{
	const auto key = category + "/" + id;
	if ( !result.definitions.emplace(key, "").second )
	{
		error = "Duplicate definition " + key;
		return false;
	}
	rapidjson::Document doc;
	result.definitionKeys.emplace(path, key);
	if ( !readObject("content/" + path, doc, error, &result.definitions.at(key)) ) { return false; }
	if ( !versionOne(doc) || !doc.HasMember("id") || doc["id"] != id.c_str() )
	{
		error = path + " expected version 1 and matching id";
		return false;
	}
	bool ok = true;
	if ( key == "classes/captain" ) { ok = readCaptainSettings(doc, result.captain, error); }
	else if ( key == "classes/cook" ) { ok = readCookSettings(doc, result.cook, error); }
	else if ( key == "items/scroll_magicmapping" )
	{
		Fields fields(doc, error);
		fields.integer("scroll_magic_mapping_base_radius", result.mappingBase, 0, 46340, true);
		fields.integer("scroll_magic_mapping_radius_per_beatitude", result.mappingBonus, 0, 46340, true);
		ok = fields.complete();
	}
	else if ( key == "abilities/rally" )
	{
		if ( !doc.HasMember("class") || doc["class"] != "captain" ) { error = path + " expected class captain"; return false; }
		Fields fields(doc, error, 3);
		fields.integer("captain_rally_cost", result.captain.rally_cost, 1, 100);
		fields.integer("captain_rally_seconds", result.captain.rally_seconds, 1, 120);
		fields.integer("captain_rally_ac", result.captain.rally_ac, 0, 100);
		fields.integer("captain_rally_mp_interval", result.captain.rally_mp_interval, 1, 60);
		ok = fields.complete();
		result.nativeAbilities.insert(id);
	}
	else if ( key == "abilities/commanding_presence" )
	{
		if ( !doc.HasMember("class") || doc["class"] != "captain" ) { error = path + " expected class captain"; return false; }
		Fields fields(doc, error, 3);
		fields.integer("captain_presence_divisor", result.captain.presence_divisor, 1, 100);
		ok = fields.complete();
		result.nativeAbilities.insert(id);
	}
	else if ( key == "abilities/double_strength" )
	{
		if ( !doc.HasMember("class") || doc["class"] != "cook" ) { error = path + " expected class cook"; return false; }
		Fields fields(doc, error, 3);
		fields.integer("cook_double_percent", result.cook.double_percent, 0, 100);
		ok = fields.complete();
		result.nativeAbilities.insert(id);
	}
	else if ( category == "abilities" )
	{
		if ( result.abilities.size() >= 128 ) { error = "At most 128 active abilities"; return false; }
		ok = readAbility(doc, result.abilities[id], error);
	}
	if ( !ok ) { error = path + " " + error; }
	return ok;
}

bool gameAsset(const std::string& path, const std::string& category)
{
	static const std::set<std::string> roots = {
		"books", "data", "images", "items", "lang", "maps", "models", "music", "sound"
	};
	static const std::set<std::string> extensions = {
		"json", "txt", "png", "bmp", "jpg", "tga", "vox", "lmp", "ogg", "wav", "mp3", "ttf"
	};
	const auto dot = path.rfind('.');
	if ( !roots.count(category) || dot == std::string::npos || !extensions.count(path.substr(dot + 1)) ) { return false; }
	const std::string first = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_";
	if ( path.find_first_not_of(first + "/. -") != std::string::npos ) { return false; }
	for ( auto slash = path.find('/'); slash != std::string::npos; slash = path.find('/', slash + 1) )
	{
		if ( first.find(path[slash + 1]) == std::string::npos ) { return false; }
	}
	return true;
}

bool discover(const std::string& dir, const std::string& category, int depth,
	Package& result, std::string& error)
{
	const std::string base = "content/" + dir;
	const bool game = dir.compare(0, 4, "game") == 0;
	const bool lua = dir.compare(0, 3, "lua") == 0;
	const bool patch = dir.compare(0, 7, "patches") == 0;
	if ( !PHYSFS_exists(base.c_str()) && !depth ) { return true; }
	std::unique_ptr<char*, decltype(&PHYSFS_freeList)> names(PHYSFS_enumerateFiles(base.c_str()), PHYSFS_freeList);
	if ( !names || depth > 12 ) { error = "Cannot enumerate or too deep " + dir; return false; }
	for ( auto entry = names.get(); *entry; ++entry )
	{
		const std::string name(*entry);
		const auto path = dir + "/" + name;
		PHYSFS_Stat info;
		if ( !PHYSFS_stat(("content/" + path).c_str(), &info) ) { error = "Cannot inspect " + path; return false; }
		if ( info.filetype == PHYSFS_FILETYPE_DIRECTORY && (game || identifier(name)) )
		{
			if ( !discover(path, depth ? category : name, depth + 1, result, error) ) { return false; }
			continue;
		}
		if ( info.filetype == PHYSFS_FILETYPE_REGULAR && name == ".gitkeep" && !info.filesize ) { continue; }
		if ( info.filetype != PHYSFS_FILETYPE_REGULAR || !depth )
		{
			error = "Invalid content path " + path;
			return false;
		}
		result.files.insert(path);
		if ( game )
		{
			if ( !gameAsset(path, category) ) { error = "Invalid game asset " + path; return false; }
			continue;
		}
		const auto id = name.substr(0, name.find('.'));
		if ( !identifier(id)
			|| name != id + (lua ? ".lua" : ".json") )
		{
			error = "Invalid content path " + path;
			return false;
		}
		if ( lua )
		{
			if ( !readBytes("content/" + path, result.scripts[path], error) ) { return false; }
		}
		else if ( patch )
		{
			rapidjson::Document doc;
			if ( !readObject("content/" + path, doc, error, &result.patches[path]) ) { return false; }
		}
		else if ( !readDefinition(path, category, id, result, error) ) { return false; }
	}
	return true;
}

bool readPackage(Package& result, std::string& error)
{
	rapidjson::Document manifest;
	if ( !readObject("content/content.json", manifest, error) ) { return false; }
	if ( manifest.MemberCount() != 6
		|| !manifest.HasMember("id") || manifest["id"] != "barony-overhaul"
		|| !manifest.HasMember("version") || !manifest["version"].IsString() || !manifest["version"].GetStringLength()
		|| !manifest.HasMember("base_game") || manifest["base_game"] != "5.0.2"
		|| !manifest.HasMember("content_schema") || !manifest["content_schema"].IsInt() || manifest["content_schema"].GetInt() != 5
		|| !manifest.HasMember("requires_engine_api") || !manifest["requires_engine_api"].IsInt() || manifest["requires_engine_api"].GetInt() != 3
		|| !manifest.HasMember("enabled") || !manifest["enabled"].IsBool() || !manifest["enabled"].GetBool() )
	{
		error = "Incompatible content.json (expected enabled v5.0.2 package, schema 5, API 3)";
		return false;
	}
	rapidjson::Document globals;
	const std::string path = "content/game/data/gameplaymodifiers.json";
	if ( !readObject(path, globals, error) ) { return false; }
	if ( !versionOne(globals) ) { error = path + " expected version 1"; return false; }
	if ( globals.MemberCount() != 1 ) { error = path + " unexpected property"; return false; }
	result.files.insert("content.json");
	for ( const char* dir : { "definitions", "lua", "patches", "game" } )
	{
		if ( !discover(dir, "", 0, result, error) ) { return false; }
	}
	for ( const std::string id : { "captain", "cook" } )
	{
		if ( !result.definitions.count("classes/" + id) ) { error = "Missing class " + id; return false; }
	}
	const std::string prefix = "game/models/monster_skins/";
	auto skin = result.files.lower_bound(prefix);
	if ( skin != result.files.end() && skin->compare(0, prefix.size(), prefix) == 0 )
	{
		for ( int i = 0; i < MonsterSkins::count; ++i )
		{
			const auto file = MonsterSkins::path(i);
			std::unique_ptr<PHYSFS_File, decltype(&PHYSFS_close)> stream(
				PHYSFS_openRead(("content/" + file).c_str()), PHYSFS_close);
			PHYSFS_uint32 x, y, z;
			if ( !result.files.count(file) || !stream
				|| !PHYSFS_readULE32(stream.get(), &x) || !PHYSFS_readULE32(stream.get(), &y)
				|| !PHYSFS_readULE32(stream.get(), &z)
				|| !x || !y || !z || x > 64 || y > 64 || z > 64
				|| PHYSFS_fileLength(stream.get()) != 780 + x * y * z )
			{
				error = "Missing or invalid monster skin " + file;
				return false;
			}
		}
	}
	return validateAbilities(result, error);
}
}

const std::string* Package::findData(const std::string& reference) const
{
	const auto path = definitionKeys.find(reference);
	const auto def = definitions.find(path != definitionKeys.end() ? path->second : reference);
	if ( def != definitions.end() ) { return &def->second; }
	const auto patch = patches.find(reference);
	return patch != patches.end() ? &patch->second : nullptr;
}

const Package& package() { return active; }

bool isPackagePath(const std::string& path)
{
	return !active.root.empty() && (path == active.root || path == active.root + "/game");
}

bool mount(const std::string& root, std::string& error)
{
	error.clear();
	Package next;
	if ( !root.empty() )
	{
		next.root = root;
		// The package supplies the Cook bonus through ration_buff. Removing that binding
		// should restore the standard minute. The package-free profile keeps its compiled bonus.
		next.cook.duration = 1;
		const char* digest = std::getenv("BARONY_CONTENT_SHA256");
		next.digest = digest ? digest : "";
		if ( !PHYSFS_mount(root.c_str(), "content", 0) )
		{
			error = "Cannot mount " + root;
			return false;
		}
		if ( !readPackage(next, error) || !PHYSFS_mount((root + "/game").c_str(), nullptr, 0) )
		{
			if ( error.empty() ) { error = "Cannot mount " + root + "/game"; }
			PHYSFS_unmount(root.c_str());
			return false;
		}
	}
	active = std::move(next);
	return true;
}
}
