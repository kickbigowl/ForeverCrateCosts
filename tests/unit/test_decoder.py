import importlib.util
import pathlib
import tempfile
import unittest
import cbor2

path = pathlib.Path(__file__).resolve().parents[2] / "tools/auctionator/market.py"
spec = importlib.util.spec_from_file_location("market", path)
market = importlib.util.module_from_spec(spec)
spec.loader.exec_module(market)


def string(data):
    return b'"' + b''.join(("\\%03d" % b).encode() for b in data) + b'"'


class Decoder(unittest.TestCase):
    def test_chunked_and_plain(self):
        day = {"m": 10.5, "a": {3: 40}, "h": {"3": 20}, "l": {3: 10}}
        part = string(cbor2.dumps({"123": day, "suffixes": True, "version": 2}))
        save = b'AUCTIONATOR_PRICE_DATABASE = {["__dbversion"]=8,["Test"]={'+part+b',serialized=true},}\n'
        db = market.decode(save)
        self.assertEqual(db["Test"]["123"], {"m": 10.5, "a":{"3":40}, "h":{"3":20}, "l":{"3":10}})
        self.assertEqual(list(market.differences({}, db))[0]["kind"], "added")
        with tempfile.TemporaryDirectory() as output:
            market.export(db, pathlib.Path(output))
            self.assertIn("10.5", (pathlib.Path(output)/"prices.csv").read_text())
        full = b'AUCTIONATOR_PRICE_DATABASE={__dbversion=8,["Test"]='+part+b'}'
        self.assertEqual(market.decode(full), db)

    def test_corruption(self):
        for raw in [b'', b'AUCTIONATOR_PRICE_DATABASE={__dbversion=9}',
                    b'AUCTIONATOR_PRICE_DATABASE={__dbversion=8,["Test"]="bad"}',
                    b'AUCTIONATOR_PRICE_DATABASE={__dbversion=8,["Test"]=os.execute("x")}']:
            with self.assertRaises((ValueError, EOFError, cbor2.CBORDecodeError)):
                market.decode(raw)

if __name__ == "__main__":
    unittest.main()
