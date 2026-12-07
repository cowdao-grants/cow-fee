// SPDX-License-Identifier: GPL-3.0-or-later
pragma solidity ^0.8;

interface IGPv2Settlement {
    function setPreSignature(bytes calldata orderUid, bool signed) external;

    function preSignature(bytes calldata orderUid) external view returns (uint256);

    function domainSeparator() external view returns (bytes32);

    function vaultRelayer() external view returns (address);
}
