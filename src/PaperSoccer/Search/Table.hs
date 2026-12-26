{-# LANGUAGE BangPatterns #-}

-- | The search's transposition table (E48-S07, issue #259): a mutable hash
-- table in 'ST' with exactly the rule of the persistent 'Data.IntMap.IntMap'
-- it replaces. A key is the full 64-bit position hash and a lookup finds
-- exactly the entry stored under it. A store keeps the old entry when it is
-- deeper, and otherwise writes the new one; a key not yet in the table is
-- added only while the table holds fewer than its capacity of keys. Entries
-- are never removed.
--
-- Open addressing with linear probing over the low bits of the hash, four
-- 'Int64's per slot (the key, the depth and bound, the score, the best child),
-- doubled when a new key would fill more than half of it, so it grows with the search and a small
-- search allocates a small table.
--
-- The words are 'Int64', not 'Int', so the key is the full hash on a 32-bit
-- target too (the wasm build of the training-mode experiment, step 2). On a
-- 64-bit host the two have the same representation and order.
module PaperSoccer.Search.Table
  ( Bound (..)
  , Entry (..)
  , Table
  , new
  , lookup
  , store
  , size
  ) where

import Control.Monad.ST (ST)
import Data.Bits (shiftL, shiftR, (.&.), (.|.))
import Data.Int (Int64)
import Data.Vector.Unboxed.Mutable qualified as VUM
import Prelude hiding (lookup)

data Bound = Exact | Lower | Upper
  deriving (Eq, Show)

data Entry = Entry
  { eDepth :: !Int
  , eBound :: !Bound
  , eScore :: !Int
  , eBest :: !Int64
  -- ^ the hash of the best child, or 0
  }
  deriving (Eq, Show)

-- | The slots, the number of keys and the most keys the table takes. A slot
-- is four 'Int64's: the key, the depth shifted left by two with the bound in
-- the low bits (1, 2 or 3, so a used slot is never 0), the score and the
-- best child. A slot whose second word is 0 is free.
data Table s = Table !(VUM.MVector s Int64) !Int !Int

-- | An empty table that takes at most this many keys.
new :: Int -> ST s (Table s)
new cap = do
  t <- VUM.replicate (4 * initialSlots) 0
  pure (Table t 0 cap)

-- | The slots a new table starts with (a power of two).
initialSlots :: Int
initialSlots = 2 ^ (10 :: Int)

-- | The number of keys in the table.
size :: Table s -> Int
size (Table _ c _) = c

-- | The slot of the key, or the free slot where the probe for it stopped,
-- as the index of its first word; True when the key is there.
probe :: VUM.MVector s Int64 -> Int64 -> ST s (Int, Bool)
probe t k = go (fromIntegral k .&. mask)
  where
    mask = VUM.length t `shiftR` 2 - 1
    go !i = do
      let j = i `shiftL` 2
      m <- VUM.unsafeRead t (j + 1)
      if m == 0
        then pure (j, False)
        else do
          x <- VUM.unsafeRead t j
          if x == k then pure (j, True) else go ((i + 1) .&. mask)
{-# INLINE probe #-}

lookup :: Table s -> Int64 -> ST s (Maybe Entry)
lookup (Table t _ _) k = do
  (j, found) <- probe t k
  if not found
    then pure Nothing
    else do
      m <- VUM.unsafeRead t (j + 1)
      v <- VUM.unsafeRead t (j + 2)
      b <- VUM.unsafeRead t (j + 3)
      pure (Just (Entry (fromIntegral (m `shiftR` 2)) (decodeBound (m .&. 3)) (fromIntegral v) b))

-- | The replacement rule: an entry already under the key stays when it is
-- deeper than the new one, otherwise the new one takes its place; a new key
-- is added only while the table has fewer keys than its capacity.
store :: Table s -> Int64 -> Entry -> ST s (Table s)
store tab@(Table t c cap) k e = do
  (j, found) <- probe t k
  if found
    then do
      m <- VUM.unsafeRead t (j + 1)
      if m `shiftR` 2 > fromIntegral (eDepth e) then pure tab else tab <$ write t j k e
    else
      if c >= cap
        then pure tab
        else
          if 2 * (c + 1) > VUM.length t `shiftR` 2
            then do
              t' <- grow t
              (j', _) <- probe t' k
              write t' j' k e
              pure (Table t' (c + 1) cap)
            else do
              write t j k e
              pure (Table t (c + 1) cap)

write :: VUM.MVector s Int64 -> Int -> Int64 -> Entry -> ST s ()
write t j k (Entry d b v best) = do
  VUM.unsafeWrite t j k
  VUM.unsafeWrite t (j + 1) (fromIntegral d `shiftL` 2 .|. encodeBound b)
  VUM.unsafeWrite t (j + 2) (fromIntegral v)
  VUM.unsafeWrite t (j + 3) best
{-# INLINE write #-}

-- | The same keys and entries in twice the slots.
grow :: VUM.MVector s Int64 -> ST s (VUM.MVector s Int64)
grow t = do
  let n = VUM.length t `shiftR` 2
  t' <- VUM.replicate (8 * n) 0
  let go !i
        | i >= n = pure t'
        | otherwise = do
            let j = i `shiftL` 2
            m <- VUM.unsafeRead t (j + 1)
            if m == 0
              then go (i + 1)
              else do
                k <- VUM.unsafeRead t j
                (j', _) <- probe t' k
                VUM.unsafeWrite t' j' k
                VUM.unsafeWrite t' (j' + 1) m
                VUM.unsafeRead t (j + 2) >>= VUM.unsafeWrite t' (j' + 2)
                VUM.unsafeRead t (j + 3) >>= VUM.unsafeWrite t' (j' + 3)
                go (i + 1)
  go 0

encodeBound :: Bound -> Int64
encodeBound Exact = 1
encodeBound Lower = 2
encodeBound Upper = 3

decodeBound :: Int64 -> Bound
decodeBound 1 = Exact
decodeBound 2 = Lower
decodeBound _ = Upper
