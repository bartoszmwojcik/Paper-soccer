module Main (main) where

import AgreementSpec qualified
import ApiSpec qualified
import HistorySpec qualified
import PvpSpec qualified
import TotpSpec qualified
import QrCodeSpec qualified
import AccountSpec qualified
import SeriesSpec qualified
import BotSpec qualified
import RulesSpec qualified
import EvalSpec qualified
import SearchSpec qualified
import SearchEvalSpec qualified
import TacticsSpec qualified
import RetreatSpec qualified
import CatalogueSpec qualified
import CandidatesSpec qualified
import AccessSpec qualified
import LearnedSpec qualified
import NodeMatrixSpec qualified
import ScoreSpec qualified
import GradingSpec qualified
import MoveFeaturesSpec qualified
import TournamentSpec qualified
import TournamentEloSpec qualified
import LeagueSpec qualified
import FromPositionsSpec qualified
import OpeningMatchSpec qualified
import BookSpec qualified
import MoveOrderSpec qualified
import BenchSpec qualified
import DemoRallySpec qualified
import LegalMaskSpec qualified
import NetOutputSpec qualified
import FeatureBitboardSpec qualified
import MoveGenSpec qualified
import TableSpec qualified
import TakebackSpec qualified
import Test.Tasty

main :: IO ()
main =
  defaultMain $
    testGroup
      "paper-soccer"
      [ RulesSpec.tests
      , AgreementSpec.tests
      , LegalMaskSpec.tests
      , NetOutputSpec.tests
      , FeatureBitboardSpec.tests
      , MoveGenSpec.tests
      , TableSpec.tests
      , SearchSpec.tests
      , SearchSpec.solverTests
      , EvalSpec.tests
      , BotSpec.tests
      , SearchEvalSpec.tests
      , TacticsSpec.tests
      , RetreatSpec.tests
      , CatalogueSpec.tests
      , CandidatesSpec.tests
      , AccessSpec.tests
      , LearnedSpec.tests
      , NodeMatrixSpec.tests
      , ScoreSpec.tests
      , GradingSpec.tests
      , TakebackSpec.tests
      , MoveFeaturesSpec.tests
      , MoveFeaturesSpec.testsQ
      , TournamentSpec.tests
      , TournamentEloSpec.tests
      , LeagueSpec.tests
      , FromPositionsSpec.tests
      , OpeningMatchSpec.tests
      , BookSpec.tests
      , MoveOrderSpec.tests
      , BenchSpec.tests
      , DemoRallySpec.tests
      , SeriesSpec.tests
      , ApiSpec.tests
      , HistorySpec.tests
      , PvpSpec.tests
      , TotpSpec.tests
      , QrCodeSpec.tests
      , AccountSpec.tests
      ]
