#include "content/ContentManager.hpp"
#include "content/Abilities.hpp"
#include <physfs.h>
#include "content/LobbyCompatibility.hpp"
#include "content/MonsterSkins.hpp"
#include <iostream>

int main(int argc, char** argv)
{
	using namespace Overhaul::Lobby;
	namespace skins = Overhaul::MonsterSkins;
	if ( skins::frame(1066) != skins::rat + 5 || skins::frame(1073) != skins::rat + 12
		|| skins::frame(1117) != skins::slime + 11 || skins::frame(1397) != skins::skeleton - 1
		|| skins::frame(1103) != skins::skeleton || skins::frame(1095) != skins::shadow
		|| skins::radius(skins::frame(131)) != 5 || skins::radius(skins::frame(210)) != 6
		|| skins::radius(skins::frame(180)) != 0 ) { return 8; }
	unsigned char packet[joinSize] = {};
	const std::string digest(64, 'B');
	if ( !write(packet, sizeof(packet), "v5.0.2", digest)
		|| !matches(packet, joinSize, "v5.0.2", digest)
		|| matches(packet, joinSize, "v5.0.2", std::string(64, '0'))
		|| matches(packet, joinSize, "v5.0.3", digest)
		|| matches(packet, 69, "v5.0.2", digest)
		|| matches(packet, joinSize, "v5.0.2", "") ) { return 6; }
	packet[protocolOffset]++;
	if ( matches(packet, joinSize, "v5.0.2", digest) ) { return 7; }
	if ( (argc != 2 && argc != 3) || !PHYSFS_init(argv[0]) ) { return 2; }
	std::string error;
	const std::string root(argv[1]);
	const bool mounted = Overhaul::mount(root, error);
	const auto& pkg = Overhaul::package();
	int result = 0;
	if ( !mounted )
	{
		std::cout << error << '\n';
		result = PHYSFS_exists("content/content.json") || !pkg.root.empty() ? 3 : 1;
	}
	else if ( argc == 3 && std::string(argv[2]) == "--files" )
	{
		for ( const auto& file : pkg.files )
		{
			// Confirm actual PhysFS reads, including native game-relative paths.
			auto* stream = PHYSFS_openRead(("content/" + file).c_str());
			if ( !stream || !PHYSFS_close(stream) ) { result = 9; }
			if ( file.compare(0, 5, "game/") == 0 )
			{
				auto* native = PHYSFS_openRead(file.substr(5).c_str());
				if ( !native || !PHYSFS_close(native) ) { result = 9; }
			}
			std::cout << file << '\n';
		}
	}
	else if ( argc == 3 && std::string(argv[2]) == "--native-abilities" )
	{
		std::cout << pkg.captain.rally_cost << ' ' << pkg.captain.rally_seconds << ' ' << pkg.captain.rally_ac
			<< ' ' << pkg.captain.rally_mp_interval << ' ' << pkg.captain.presence_divisor << ' ' << pkg.cook.double_percent << '\n';
	}
	else
	{
		auto source = PHYSFS_getRealDir("data/gameplaymodifiers.json");
		if ( !source || !Overhaul::isPackagePath(source) || !Overhaul::isPackagePath(root)
			|| !pkg.findData("classes/captain")
			|| Overhaul::isPackagePath(root + "/unrelated") ) { result = 4; }
		if ( argc == 3 )
		{
			Overhaul::Effects start, rally, ration{ 0, 0, pkg.cook.duration };
			if ( !Overhaul::runAbilities(pkg, "class_start", argv[2], 17, 9, start, error)
				|| !Overhaul::runAbilities(pkg, "rally_cast", "captain", 17, 9, rally, error)
				|| !Overhaul::runAbilities(pkg, "ration_buff", "cook", 17, 9, ration, error) )
			{
				std::cout << error << '\n';
				result = 8;
			}
			else
			{
				std::cout << "start " << start.hp << ' ' << start.mp << " rally " << rally.hp << ' '
					<< rally.mp << " ration " << ration.minutes << '\n';
			}
		}
		std::cout << pkg.cook.hp << ' ' << pkg.captain.rally_cost
			<< ' ' << pkg.captain.weapon << ' ' << pkg.mappingBase << ' ' << pkg.mappingBonus << '\n';
	}
	if ( !PHYSFS_deinit() ) { return 5; }
	return result;
}
