import { SupportedChainId } from "@cowprotocol/cow-sdk";
import { BigNumber, ethers } from "ethers";

interface NetworkDetails {
  rpcUrl: string;
  explorer: string;
  chainId: SupportedChainId;
}

export const SUPPORTED_NETWORKS = [
  "mainnet",
  "gnosis",
  "arbitrum",
  "base",
  "sepolia",
  "avalanche",
  "polygon",
  "bnb",
  "linea",
  "plasma",
  "ink",
  "robinhood",
] as const;

export const networkSpecificConfigs: Record<
  (typeof SUPPORTED_NETWORKS)[number],
  NetworkDetails
> = {
  mainnet: {
    rpcUrl: "https://eth.llamarpc.com",
    explorer: "https://explorer.cow.fi",
    chainId: SupportedChainId.MAINNET,
  },
  gnosis: {
    rpcUrl: "https://1rpc.io/gnosis",
    explorer: "https://explorer.cow.fi/gc",
    chainId: SupportedChainId.GNOSIS_CHAIN,
  },
  arbitrum: {
    rpcUrl: "https://arb1.arbitrum.io/rpc",
    explorer: "https://explorer.cow.fi/arb1",
    chainId: SupportedChainId.ARBITRUM_ONE,
  },
  base: {
    rpcUrl: "https://base.llamarpc.com",
    explorer: "https://explorer.cow.fi/base",
    chainId: SupportedChainId.BASE,
  },
  sepolia: {
    rpcUrl: "https://sepolia.drpc.org",
    explorer: "https://explorer.cow.fi/sepolia",
    chainId: SupportedChainId.SEPOLIA,
  },
  avalanche: {
    rpcUrl: "https://api.avax.network/ext/bc/C/rpc",
    explorer: "https://explorer.cow.fi/avax",
    chainId: SupportedChainId.AVALANCHE,
  },
  polygon: {
    rpcUrl: "https://polygon-rpc.com",
    explorer: "https://explorer.cow.fi/pol",
    chainId: SupportedChainId.POLYGON,
  },
  bnb: {
    rpcUrl: "https://bsc-dataseed.bnbchain.org",
    explorer: "https://explorer.cow.fi/bnb",
    chainId: SupportedChainId.BNB,
  },
  linea: {
    rpcUrl: "https://rpc.linea.build",
    explorer: "https://explorer.cow.fi/linea",
    chainId: SupportedChainId.LINEA,
  },
  plasma: {
    rpcUrl: "https://rpc.plasma.to",
    explorer: "https://explorer.cow.fi/plasma",
    chainId: SupportedChainId.PLASMA,
  },
  ink: {
    rpcUrl: "https://rpc-gel.inkonchain.com",
    explorer: "https://explorer.cow.fi/ink",
    chainId: SupportedChainId.INK,
  },
  robinhood: {
    rpcUrl: "https://rpc.mainnet.chain.robinhood.com",
    explorer: "https://explorer.cow.fi/robinhood",
    chainId: SupportedChainId.ROBINHOOD,
  },
};

export const MONERIUM_V1_TOKENS: Partial<
  Record<(typeof SUPPORTED_NETWORKS)[number], string[]>
> = {
  mainnet: ["0x3231Cb76718CDeF2155FC47b5286d82e6eDA273f"],
  gnosis: [
    "0xcB444e90D8198415266c6a2724b7900fb12FC56E",
    "0x5Cb9073902F2035222B9749F8fB0c9BFe5527108",
    "0x20E694659536C6B46e4B8BE8f6303fFCD8d1dF69",
    "0xD8F84BF2E036A3c8E4c0e25ed2aAe0370F3CCca8",
  ],
  polygon: [
    "0x18ec0A6E18E5bc3784fDd3a3634b31245ab704F6",
    "0x75792CBDb361d80ba89271a079EfeE62c29FA324",
    "0x64E97c1a6535afD4a313eF46F88A64a34250B719",
    "0xf1bBf27A9D659D326efBfa5D284EBaeFB803983D",
  ],
};

export interface IConfig {
  chainId: SupportedChainId;
  privateKey: string;
  options: object;
  maxOrders: number;
  module: string;
  gpv2Settlement: string;
  vaultRelayer: string;
  rpcUrl: string;
  maxFeePerGas?: BigNumber;
  maxPriorityFeePerGas?: BigNumber;
  network: (typeof SUPPORTED_NETWORKS)[number];
  wrappedNativeToken: string;
  minOut: bigint;
  targetSafe: string;
  receiver: string;
  buyAmountSlippageBps: number;
  keeper: string;
  appData: string;
  tokenListStrategy: "explorer" | "chain";
  lookbackRange: number;
  confirmDrip: boolean;
  leaveDust: BigNumber;
}
