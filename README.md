# Monad Dungeon Quest Contracts

基于 Hardhat + TypeScript 的合约工程，内置 Monad Testnet 网络（chainId 10143）。

## 快速开始

1. 安装依赖：

```bash
npm install
```

2. 配置环境变量：

```bash
cp .env.example .env
# 编辑 .env，填入 PRIVATE_KEY 与（可选）MONAD_RPC_URL
```

3. 编译：

```bash
npm run compile
```

4. 部署到 Monad Testnet：

```bash
npm run deploy:monad
```

## 网络
- chainId: 10143
- 默认 RPC: https://testnet-rpc.monad.xyz
- 建议 gasPrice: 50 gwei（测试网固定基准费）

## 合约 GameTower.sol 核心
- 地图：owner 上传 `setLevel(level, tiles)`，`tiles` 长度为 100（10x10，每格 `uint8`）。
- 瓦片：0 floor, 1 wall, 2 treasure(+1), 3 portal(进下一层), 4 start, 5 chest(+1..+5)。
- 玩家：`startGame(level)` 从该层 start 坐标开始；`step(direction)` 逐步移动（Up/Down/Left/Right）。
- 事件：`StepResult(player, level, x, y, tile, moved, advanced, collected, amount)`。
- 统计：`getPlayer(address)` 返回步数与累计宝石数 `gems`。

注意：宝物/宝箱收集按玩家维度用位图去重；传送门会将玩家位置重置到下一层的起点。 