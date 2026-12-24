import PaperSoccer.QrCode
import qualified Data.ByteString as BS
import qualified Data.Text as T
import Numeric (readHex, showHex)
import Data.Word
main = do
  gold <- map (head . words) . lines <$> readFile "golden.txt"
  let hexes = gold ++ map toHex extra
      extra = [ BS.pack [ fromIntegral ((i * 37 + k * 11) `mod` 256) | i <- [1 .. n] ] | (k, n) <- zip [1..] [0, 1, 14, 15, 26, 27, 62, 63, 106, 107, 122, 123, 152, 153, 180, 181, 212] ]
  mapM_ (\h -> case encodeWith Nothing (fromHex h) of
                 Just s -> putStrLn (unwords (h' h : show (symbolVersion s) : show (symbolMask s) : map T.unpack (toRows (symbolRows s))))
                 Nothing -> error h) hexes
 where
  h' h = if null h then "-" else h
  toHex = concatMap (\w -> let s = showHex w "" in if length s == 1 then '0':s else s) . BS.unpack
  fromHex (a:b:r) = BS.cons (fst (head (readHex [a,b]))) (fromHex r)
  fromHex _ = BS.empty
