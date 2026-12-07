import { ethers } from "ethers";
import { tokensFromTransferLogs } from "./getTokenBalances";

const TOKEN_A = "0x1111111111111111111111111111111111111111";
const TOKEN_B = "0x2222222222222222222222222222222222222222";
const NFT = "0x3333333333333333333333333333333333333333";

const log = (address: string, topicCount: number): ethers.providers.Log =>
  ({
    address,
    topics: Array(topicCount).fill(ethers.constants.HashZero),
  } as unknown as ethers.providers.Log);

describe("tokensFromTransferLogs", () => {
  it("returns each ERC-20 token once, checksummed", () => {
    const tokens = tokensFromTransferLogs([
      log(TOKEN_A, 3),
      log(TOKEN_B.toUpperCase().replace("0X", "0x"), 3),
      log(TOKEN_A, 3),
    ]);
    expect(tokens).toEqual([
      ethers.utils.getAddress(TOKEN_A),
      ethers.utils.getAddress(TOKEN_B),
    ]);
  });

  it("skips ERC-721 transfers, which index the token id", () => {
    expect(tokensFromTransferLogs([log(NFT, 4), log(TOKEN_A, 3)])).toEqual([
      ethers.utils.getAddress(TOKEN_A),
    ]);
  });

  it("returns nothing when there are no logs", () => {
    expect(tokensFromTransferLogs([])).toEqual([]);
  });
});
