{-# LANGUAGE OverloadedStrings #-}

-- | E55-S03 (issue #334): the sample rally on the front page is a recorded
-- file, @web/demo-rally.json@. Every pass must be legal in both engines, the
-- recorded seat and bounce flag must match what the engines say, and the
-- rally must end in a goal for the player who plays the last pass.
module DemoRallySpec (tests) where

import Data.Aeson (Value (..), eitherDecodeStrict)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString qualified as BS
import Data.Foldable (toList)
import Data.Scientific (toBoundedInteger)
import Data.Text (unpack)
import PaperSoccer.Board
import PaperSoccer.Engine
import Test.Tasty
import Test.Tasty.HUnit

data Rec = Rec {rx :: Int, ry :: Int, rseat :: Int, rbounce :: Bool}

tests :: TestTree
tests =
  testGroup
    "demo rally (E55-S03)"
    [ testCase "web/demo-rally.json is legal in both engines and ends in a goal" $ do
        (size, recs) <- load
        check readable size recs
        check bitboard size recs
    , testCase "it has a sensible length and at least one bounce" $ do
        (_, recs) <- load
        assertBool "8 to 16 passes" (length recs >= 8 && length recs <= 16)
        assertBool "a bounce" (any rbounce recs)
    ]

load :: IO (Size, [Rec])
load = do
  raw <- BS.readFile "web/demo-rally.json"
  v <- either (assertFailure . ("bad JSON: " <>)) pure (eitherDecodeStrict raw)
  case v of
    Object o -> do
      size <- case KeyMap.lookup "size" o of
        Just (String s) | Just z <- parseSize (unpack s) -> pure z
        _ -> assertFailure "size is missing or unknown"
      case KeyMap.lookup "about" o of
        Just (String _) -> pure ()
        _ -> assertFailure "about string is missing"
      recs <- case KeyMap.lookup "passes" o of
        Just (Array a) -> mapM rec (toList a)
        _ -> assertFailure "passes is missing"
      pure (size, recs)
    _ -> assertFailure "top level is not an object"
  where
    rec (Object p) = do
      let int k = case KeyMap.lookup k p >>= num of
            Just n -> pure n
            Nothing -> assertFailure ("pass without integer " <> show k)
          num (Number n) = toBoundedInteger n
          num _ = Nothing
      x <- int "x"
      y <- int "y"
      s <- int "seat"
      b <- case KeyMap.lookup "bounce" p of
        Just (Bool t) -> pure t
        _ -> assertFailure "pass without bounce"
      pure (Rec x y s b)
    rec _ = assertFailure "pass is not an object"

check :: Engine p -> Size -> [Rec] -> Assertion
check e size = go (0 :: Int) (newGame e size)
  where
    name = engineName e
    go _ p [] = case ending e p of
      Just (Goal _) -> pure ()
      r -> assertFailure (name <> ": the rally does not end in a goal: " <> show r)
    go i p (r : rest) = do
      let who = toMove e p
          here = ballAt e p
          target = (rx r, ry r)
      assertEqual (name <> " pass " <> show i <> ": seat") (if who == First then 0 else 1) (rseat r)
      d <- case [d' | d' <- legalPasses e p, step d' here == target] of
        d' : _ -> pure d'
        [] -> assertFailure (name <> " pass " <> show i <> ": " <> show target <> " is not legal from " <> show here)
      case passAs e who d p of
        Left err -> assertFailure (name <> " pass " <> show i <> ": " <> describePassError err)
        Right p' -> do
          assertEqual (name <> " pass " <> show i <> ": bounce") (rbounce r) (ending e p' == Nothing && toMove e p' == who)
          assertBool (name <> " pass " <> show i <> ": game over too early") (ending e p == Nothing)
          go (i + 1) p' rest
