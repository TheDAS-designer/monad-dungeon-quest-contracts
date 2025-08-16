// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract GameTower is Ownable {
	// 常量定义
	uint8 public constant GRID_SIZE = 10; // 10x10
	uint8 public constant TILE_FLOOR = 0;
	uint8 public constant TILE_WALL = 1;
	uint8 public constant TILE_TREASURE = 2; // 钻石（固定+1）
	uint8 public constant TILE_PORTAL = 3;   // 传送门（下一层）
	uint8 public constant TILE_START = 4;    // 起点
	uint8 public constant TILE_CHEST = 5;    // 随机宝箱（+1..+5）

	// level => 100字节(每格一个uint8)
	mapping(uint32 level => bytes tiles) private _levelTiles;
	mapping(uint32 level => bool exists) private _levelExists;

	struct PlayerState {
		uint32 level;
		uint8 x;
		uint8 y;
		uint64 steps;
		uint64 gems;
		bool started;
	}
	mapping(address player => PlayerState) private _players;

	// 每层100格的已收集标记（按 bit 位记录），每位对应 index=y*10+x。
	mapping(address player => mapping(uint32 level => uint128 bitmap)) private _collected;

	event LevelUpdated(uint32 indexed level);
	event PlayerStarted(address indexed player, uint32 indexed level, uint8 x, uint8 y);
	event StepResult(
		address indexed player,
		uint32 indexed level,
		uint8 x,
		uint8 y,
		uint8 tile,
		bool moved,
		bool advanced,
		bool collected,
		uint16 amount
	);

	constructor(address initialOwner) Ownable(initialOwner) {}

	// ============ 地图管理 ============
	function setLevel(uint32 level, bytes calldata tiles) external onlyOwner {
		require(tiles.length == GRID_SIZE * GRID_SIZE, "tiles length");
		_levelTiles[level] = tiles;
		_levelExists[level] = true;
		emit LevelUpdated(level);
	}

	function setLevels(uint32[] calldata levels, bytes[] calldata tiles) external onlyOwner {
		require(levels.length == tiles.length, "length mismatch");
		for (uint256 i = 0; i < levels.length; i++) {
			require(tiles[i].length == GRID_SIZE * GRID_SIZE, "tiles length");
			_levelTiles[levels[i]] = tiles[i];
			_levelExists[levels[i]] = true;
			emit LevelUpdated(levels[i]);
		}
	}

	// 便捷：用 uint8[100] 动态数组上链
	function setLevelArray(uint32 level, uint8[] calldata tilesArray) external onlyOwner {
		require(tilesArray.length == GRID_SIZE * GRID_SIZE, "tiles length");
		bytes memory packed = new bytes(GRID_SIZE * GRID_SIZE);
		for (uint256 i = 0; i < tilesArray.length; i++) {
			packed[i] = bytes1(uint8(tilesArray[i]));
		}
		_levelTiles[level] = packed;
		_levelExists[level] = true;
		emit LevelUpdated(level);
	}

	function setLevelsArray(uint32[] calldata levels, uint8[][] calldata tilesArrays) external onlyOwner {
		require(levels.length == tilesArrays.length, "length mismatch");
		for (uint256 i = 0; i < levels.length; i++) {
			require(tilesArrays[i].length == GRID_SIZE * GRID_SIZE, "tiles length");
			bytes memory packed = new bytes(GRID_SIZE * GRID_SIZE);
			for (uint256 j = 0; j < tilesArrays[i].length; j++) {
				packed[j] = bytes1(uint8(tilesArrays[i][j]));
			}
			_levelTiles[levels[i]] = packed;
			_levelExists[levels[i]] = true;
			emit LevelUpdated(levels[i]);
		}
	}

	function levelExists(uint32 level) public view returns (bool) {
		return _levelExists[level];
	}

	function getLevelTiles(uint32 level) external view returns (bytes memory) {
		require(_levelExists[level], "level !exist");
		return _levelTiles[level];
	}

	// ============ 玩家流程 ============
	function startGame(uint32 level) external {
		require(_levelExists[level], "level !exist");
		(uint8 sx, uint8 sy) = _findStart(level);
		_players[msg.sender] = PlayerState({
			level: level,
			x: sx,
			y: sy,
			steps: 0,
			gems: 0,
			started: true
		});
		// 清空该玩家所有层的收集位图（可选：仅清空当前层）。为简洁仅清空当前层。
		_collected[msg.sender][level] = 0;
		emit PlayerStarted(msg.sender, level, sx, sy);
	}

	enum Direction { Up, Down, Left, Right }

	function step(Direction direction) external {
		PlayerState memory p = _players[msg.sender];
		require(p.started, "not started");
		require(_levelExists[p.level], "level !exist");

		(int8 nx, int8 ny) = (int8(p.x), int8(p.y));
		if (direction == Direction.Up) ny -= 1;
		else if (direction == Direction.Down) ny += 1;
		else if (direction == Direction.Left) nx -= 1;
		else if (direction == Direction.Right) nx += 1;

		bool moved = false;
		bool advanced = false;
		bool collected = false;
		uint16 amount = 0;

		if (_inBounds(nx, ny)) {
			uint8 tile = _tileAt(p.level, uint8(nx), uint8(ny));
			if (tile != TILE_WALL) {
				// 成功移动
				p.x = uint8(nx);
				p.y = uint8(ny);
				p.steps += 1;
				moved = true;

				(uint16 got, bool didCollect) = _maybeCollect(msg.sender, p.level, p.x, p.y, tile, p.steps);
				if (didCollect) {
					p.gems += got;
					collected = true;
					amount = got;
				}

				if (tile == TILE_PORTAL) {
					uint32 nextLevel = p.level + 1;
					require(_levelExists[nextLevel], "next level !exist");
					(uint8 sx, uint8 sy) = _findStart(nextLevel);
					p.level = nextLevel;
					p.x = sx;
					p.y = sy;
					advanced = true;
					// 重置该新层的收集位图（本玩家）
					_collected[msg.sender][nextLevel] = 0;
				}
			}

			_players[msg.sender] = p;
			emit StepResult(msg.sender, p.level, p.x, p.y, tile, moved, advanced, collected, amount);
			return;
		}

		// 越界：不移动，仅发事件，tile 视为墙
		_players[msg.sender] = p;
		emit StepResult(msg.sender, p.level, p.x, p.y, TILE_WALL, false, false, false, 0);
	}

	// ============ 只读 ============
	function getPlayer(address player) external view returns (PlayerState memory) {
		return _players[player];
	}

	// ============ 内部工具 ============
	function _tileAt(uint32 level, uint8 x, uint8 y) internal view returns (uint8) {
		bytes storage tiles = _levelTiles[level];
		uint256 idx = uint256(y) * GRID_SIZE + uint256(x);
		return uint8(tiles[idx]);
	}

	function _inBounds(int8 x, int8 y) internal pure returns (bool) {
		return x >= 0 && x < int8(GRID_SIZE) && y >= 0 && y < int8(GRID_SIZE);
	}

	function _findStart(uint32 level) internal view returns (uint8 sx, uint8 sy) {
		bytes storage tiles = _levelTiles[level];
		for (uint256 i = 0; i < GRID_SIZE * GRID_SIZE; i++) {
			if (uint8(tiles[i]) == TILE_START) {
				return (uint8(i % GRID_SIZE), uint8(i / GRID_SIZE));
			}
		}
		revert("no start");
	}

	function _bitIndex(uint8 x, uint8 y) internal pure returns (uint8) {
		return y * GRID_SIZE + x; // 0..99
	}

	function _maybeCollect(
		address player,
		uint32 level,
		uint8 x,
		uint8 y,
		uint8 tile,
		uint64 stepsSoFar
	) internal returns (uint16 amount, bool did) {
		if (tile != TILE_TREASURE && tile != TILE_CHEST) {
			return (0, false);
		}
		uint8 b = _bitIndex(x, y);
		uint128 mask = uint128(1) << b;
		uint128 bits = _collected[player][level];
		if (bits & mask != 0) {
			return (0, false); // 已收集
		}

		if (tile == TILE_TREASURE) {
			amount = 3;
		} else {
			// 简单伪随机：1..5
			uint256 r = uint256(keccak256(abi.encodePacked(block.prevrandao, player, level, x, y, stepsSoFar)));
			amount = uint16((r % 5) + 1);
		}
		_collected[player][level] = bits | mask;
		return (amount, true);
	}
} 