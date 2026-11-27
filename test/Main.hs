module Main (main) where

import AgreementSpec qualified
import ApiSpec qualified
import BotSpec qualified
import RulesSpec qualified
import Test.Tasty

main :: IO ()
main =
  defaultMain $
    testGroup
      "paper-soccer"
      [ RulesSpec.tests
      , AgreementSpec.tests
      , BotSpec.tests
      , ApiSpec.tests
      ]
