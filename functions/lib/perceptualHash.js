// Hamming distance between two hex-encoded 64-bit perceptual (dHash)
// hashes — mirrors lib/utils/perceptual_hash.dart on the Flutter side
// exactly (same threshold, same bit-difference math), so both sides agree
// on what counts as "the same physical item." See that file's doc comment
// for why a perceptual hash, not a cryptographic one, is used here: it
// measures visual similarity, which is what's needed to catch a package
// swapped for a visually different one between two supply-chain stages.
const SIMILARITY_THRESHOLD = 20;

function hammingDistance(hashA, hashB) {
  if (!hashA || !hashB) return null;
  try {
    const a = BigInt('0x' + hashA);
    const b = BigInt('0x' + hashB);
    let xor = a ^ b;
    let count = 0;
    while (xor > 0n) {
      if (xor & 1n) count++;
      xor >>= 1n;
    }
    return count;
  } catch (_) {
    return null;
  }
}

/// True if two evidence photos are similar enough to plausibly be the same
/// physical item. Missing hashes (either side) are treated as "no signal,
/// can't tell" rather than a mismatch — this is a detection aid, not a
/// strict gate that should block legitimate shipments just because an
/// older evidence record predates this feature.
function isPlausiblySameItem(hashA, hashB) {
  const distance = hammingDistance(hashA, hashB);
  if (distance === null) return true;
  return distance <= SIMILARITY_THRESHOLD;
}

module.exports = { hammingDistance, isPlausiblySameItem, SIMILARITY_THRESHOLD };
