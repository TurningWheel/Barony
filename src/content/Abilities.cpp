#include "Abilities.hpp"
#include "ClassNames.hpp"
#include <algorithm>
#include <cstdlib>
#include <memory>
#include <rapidjson/document.h>
extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

namespace Overhaul
{
namespace
{
constexpr size_t memoryLimit = 512 * 1024;
void* allocate(void* ud, void* ptr, size_t oldSize, size_t newSize)
{
	auto& used = *static_cast<size_t*>(ud);
	if ( !ptr ) { oldSize = 0; } // Lua can pass a type tag for new allocations.
	if ( !newSize )
	{
		used -= oldSize;
		std::free(ptr);
		return nullptr;
	}
	if ( newSize > memoryLimit - used + oldSize ) { return nullptr; }
	void* result = std::realloc(ptr, newSize);
	if ( result ) { used = used - oldSize + newSize; }
	return result;
}

void interrupt(lua_State* state, lua_Debug*)
{
	luaL_error(state, "instruction limit exceeded");
}

struct Invocation
{
	const Ability& ability;
	const std::string& classId;
	int hp, mp, minutes;
	const rapidjson::Value* data;
};

// Called inside lua_pcall. Keep all C++ ownership on the caller's side of Lua errors.
void pushValue(lua_State* state, const rapidjson::Value& value)
{
	luaL_checkstack(state, 4, "definition depth");
	if ( value.IsObject() )
	{
		lua_createtable(state, 0, value.MemberCount());
		for ( auto it = value.MemberBegin(); it != value.MemberEnd(); ++it )
		{
			pushValue(state, it->value);
			lua_setfield(state, -2, it->name.GetString());
		}
	}
	else if ( value.IsArray() )
	{
		lua_createtable(state, value.Size(), 0);
		for ( rapidjson::SizeType i = 0; i < value.Size(); ++i )
		{
			pushValue(state, value[i]);
			lua_rawseti(state, -2, i + 1);
		}
	}
	else if ( value.IsBool() ) { lua_pushboolean(state, value.GetBool()); }
	else if ( value.IsInt64() ) { lua_pushinteger(state, value.GetInt64()); }
	else if ( value.IsNumber() ) { lua_pushnumber(state, value.GetDouble()); }
	else if ( value.IsString() ) { lua_pushlstring(state, value.GetString(), value.GetStringLength()); }
	else { lua_pushnil(state); }
}

int invoke(lua_State* state)
{
	const auto& ctx = *static_cast<const Invocation*>(lua_touserdata(state, 1));
	lua_createtable(state, 0, 7);
	lua_pushstring(state, ctx.classId.c_str()); lua_setfield(state, -2, "class");
	lua_pushinteger(state, ctx.ability.power); lua_setfield(state, -2, "power");
	lua_pushinteger(state, ctx.hp); lua_setfield(state, -2, "hp");
	lua_pushinteger(state, ctx.mp); lua_setfield(state, -2, "mp");
	lua_pushinteger(state, ctx.minutes); lua_setfield(state, -2, "minutes");
	if ( ctx.data )
	{
		pushValue(state, *ctx.data);
		lua_setfield(state, -2, "data");
	}
	lua_call(state, 1, 1);
	return 1;
}

bool execute(const std::string& path, const std::string& code, std::string& error,
	const Invocation* ctx = nullptr, Effects* result = nullptr)
{
	size_t used = 0;
	std::unique_ptr<lua_State, decltype(&lua_close)> owner(lua_newstate(allocate, &used), lua_close);
	auto* state = owner.get();
	if ( !state ) { error = path + " could not allocate Lua state"; return false; }
	// Fresh VM. No libraries, package loader, filesystem, clock, RNG or engine pointers.
	lua_sethook(state, interrupt, LUA_MASKCOUNT, 20000);
	lua_pushcfunction(state, invoke);
	lua_pushlightuserdata(state, const_cast<Invocation*>(ctx));
	if ( luaL_loadbufferx(state, code.data(), code.size(), path.c_str(), "t") != LUA_OK
		|| (ctx && lua_pcall(state, 2, 1, 0) != LUA_OK) )
	{
		const char* message = lua_type(state, -1) == LUA_TSTRING ? lua_tostring(state, -1) : nullptr;
		error = path + " " + (message ? message : "Lua error");
		return false;
	}
	if ( !ctx ) { return true; }
	if ( !lua_istable(state, -1) ) { error = path + " expected an effect table"; return false; }
	const bool ration = ctx->ability.event == "ration_buff";
	lua_pushnil(state);
	while ( lua_next(state, -2) )
	{
		size_t size = 0;
		const char* key = lua_type(state, -2) == LUA_TSTRING ? lua_tolstring(state, -2, &size) : nullptr;
		const std::string field(key ? key : "", size);
		const auto value = lua_tointeger(state, -1);
		if ( !lua_isinteger(state, -1) || value < (ration ? 1 : 0) || value > 100 ||
			(ration ? field != "minutes" : (field != "hp" && field != "mp")) )
		{
			error = path + (ration ? " expected minutes from 1 to 100" : " expected hp or mp from 0 to 100");
			return false;
		}
		const int amount = static_cast<int>(value);
		if ( field == "minutes" ) { result->minutes = amount; }
		if ( field == "hp" ) { result->hp = std::min(100, result->hp + amount); }
		if ( field == "mp" ) { result->mp = std::min(100, result->mp + amount); }
		lua_pop(state, 1);
	}
	return true;
}
}

bool runAbilities(const Package& source, const std::string& event, const std::string& classId,
	int hp, int mp, Effects& out, std::string& error)
{
	Effects pending = out;
	for ( const auto& entry : source.abilities )
	{
		const auto& ability = entry.second;
		if ( ability.event != event || (ability.target != "all" && ability.target != classId) ) { continue; }
		rapidjson::Document data;
		if ( !ability.data.empty() )
		{
			const auto* json = source.findData(ability.data);
			if ( !json ) { error = entry.first + " missing data " + ability.data; return false; }
			data.Parse(json->c_str());
		}
		const Invocation ctx{ ability, classId, hp, mp, pending.minutes, ability.data.empty() ? nullptr : &data };
		if ( !execute(ability.script, source.scripts.at(ability.script), error, &ctx, &pending) )
		{
			error = entry.first + " " + error;
			return false;
		}
	}
	out = pending;
	return true;
}

bool validateAbilities(const Package& source, std::string& error)
{
	for ( const auto& entry : source.scripts )
	{
		if ( !execute(entry.first, entry.second, error) ) { return false; }
	}
	for ( const auto& entry : source.abilities )
	{
		const auto& ability = entry.second;
		if ( !source.scripts.count(ability.script) || (!ability.data.empty() && !source.findData(ability.data)) )
		{
			error = entry.first + " missing script or data reference " + ability.script + " " + ability.data;
			return false;
		}
	}
	for ( const auto& name : playerClassInternalNames )
	{
		const auto id = name.substr(6);
		for ( auto event : { "class_start", "ration_buff", "rally_cast" } )
		{
			if ( std::string(event) == "rally_cast" && id != "captain" ) { continue; }
			Effects sample{ 0, 0, id == "cook" ? source.cook.duration : 1 };
			if ( !runAbilities(source, event, id, 30, 20, sample, error) ) { return false; }
		}
	}
	return true;
}
}
