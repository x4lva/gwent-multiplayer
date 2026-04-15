package red.game.witcher3.menus.gwint
{
	public class SeededRandom
	{
		private static var _seed:uint = 1;
		private static var _initialized:Boolean = false;

		public static function setSeed(seed:uint):void {
			_seed = seed;
			_initialized = true;
		}

		public static function get initialized():Boolean {
			return _initialized;
		}

		public static function get seed():uint {
			return _seed;
		}

		public static function random():Number {
			_seed = (_seed * 1103515245 + 12345) & 0x7FFFFFFF;
			return _seed / 0x7FFFFFFF;
		}

		public static function randomInt(max:int):int {
			return Math.min(Math.floor(random() * max), max - 1);
		}
	}
}
