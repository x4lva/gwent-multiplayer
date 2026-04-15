package red.game.witcher3.menus.gwint
{
	public class GwintMultiplayerManager
	{
		public static const ACTION_PLAY_CARD:String = "PLAYCARD";
		public static const ACTION_PLAY_CARD_ON_CARD:String = "PLAYCARDONTARGET";
		public static const ACTION_USE_LEADER:String = "USELEADER";
		public static const ACTION_PASS_TURN:String = "PASSTURN";
		public static const ACTION_MULLIGAN_ACCEPT:String = "MULLIGANACCEPT";
		public static const ACTION_MULLIGAN_DONE:String = "MULLIGANDONE";
		public static const ACTION_COIN_CHOICE:String = "COINCHOICE";
		public static const ACTION_QUIT_GAME:String = "QUITGAME";
		public static const ACTION_PLAY_GLOBAL:String = "PLAYGLOBAL";
		public static const ACTION_NURSE_CHOICE:String = "NURSECHOICE";
		
		private static var _instance:GwintMultiplayerManager;
		
		private var _remoteController:RemotePlayerController;
		private var _sendMessageFunc:Function;
		
		private var _pendingMulliganAcceptId:int = -1;
		private var _pendingMulliganDone:Boolean = false;
		private var _pendingCoinChoice:int = -1;

		private var _sendSeq:int = 0;
		
		function GwintMultiplayerManager(remoteCtrl:RemotePlayerController, sendFunc:Function) {
			_instance = this;
			_remoteController = remoteCtrl;
			_sendMessageFunc = sendFunc;
		}
		
		public static function getInstance():GwintMultiplayerManager {
			return _instance;
		}
		
		public function get enabled():Boolean {
			return _remoteController != null;
		}
		
		public function sendPlayCard(cardInstanceId:int, targetSlotId:int, targetPlayerId:int):void {
			var remotePlayerId:int = targetPlayerId;
			if (targetPlayerId == CardManager.PLAYER_1) {
				remotePlayerId = CardManager.PLAYER_2;
			} else if (targetPlayerId == CardManager.PLAYER_2) {
				remotePlayerId = CardManager.PLAYER_1;
			}
			// PLAYER_INVALID (weather slots etc.) passes through unchanged
			var card:CardInstance = CardManager.getInstance().getCardInstance(cardInstanceId);
			var templateId:int = card ? card.templateId : -1;
			send(ACTION_PLAY_CARD + "_" + cardInstanceId + "_" + targetSlotId + "_" + remotePlayerId + "_" + templateId);
		}

		public function sendPlayCardOnCard(cardInstanceId:int, targetCardInstanceId:int):void {
			send(ACTION_PLAY_CARD_ON_CARD + "_" + cardInstanceId + "_" + targetCardInstanceId);
		}

		public function sendUseLeader():void {
			send(ACTION_USE_LEADER);
		}

		public function sendPassTurn():void {
			send(ACTION_PASS_TURN);
		}

		public function sendMulliganAccept(cardInstanceId:int):void {
			send(ACTION_MULLIGAN_ACCEPT + "_" + cardInstanceId);
		}

		public function sendMulliganDone():void {
			send(ACTION_MULLIGAN_DONE);
		}

		public function sendCoinChoice(goFirst:Boolean):void {
			send(ACTION_COIN_CHOICE + "_" + (goFirst ? "1" : "0"));
		}

		public function sendQuitGame():void {
			send(ACTION_QUIT_GAME);
		}

		public function sendPlayGlobalEffect(cardInstanceId:int):void {
			var card:CardInstance = CardManager.getInstance().getCardInstance(cardInstanceId);
			var templateId:int = card ? card.templateId : -1;
			send(ACTION_PLAY_GLOBAL + "_" + cardInstanceId + "_" + templateId);
		}

		public function sendNurseChoice(chosenInstanceId:int):void {
			send(ACTION_NURSE_CHOICE + "_" + chosenInstanceId);
		}

		private var _pendingNurseChoiceId:int = -1;

		public function hasPendingNurseChoice():Boolean {
			return _pendingNurseChoiceId >= 0;
		}

		public function popPendingNurseChoice():int {
			var id:int = _pendingNurseChoiceId;
			_pendingNurseChoiceId = -1;
			return id;
		}

		private var _pendingQuit:Boolean = false;

		public function hasPendingQuit():Boolean {
			return _pendingQuit;
		}

		public function popPendingQuit():Boolean {
			var val:Boolean = _pendingQuit;
			_pendingQuit = false;
			return val;
		}
		
		// --- incoming: remote player actions ---
		
		public function receiveMessage(message:String):void {
			trace("GFX [MP] IN receiveMessage: " + message);
			// Strip sequence suffix "#N" used to force uniqueness
			var hashIdx:int = message.indexOf("#");
			if (hashIdx >= 0) message = message.substr(0, hashIdx);
			var parts:Array = message.split("_");
			var action:String = parts[0];
			
			switch (action) {
				case ACTION_PLAY_CARD:
					if (parts.length >= 4 && _remoteController) {
						var fallbackTemplate:int = parts.length >= 5 ? parseInt(parts[4]) : -1;
						_remoteController.receivePlayCard(parseInt(parts[1]), parseInt(parts[2]), parseInt(parts[3]), fallbackTemplate);
					}
					break;
				case ACTION_PLAY_CARD_ON_CARD:
					if (parts.length >= 3 && _remoteController) {
						_remoteController.receivePlayCardOnCard(parseInt(parts[1]), parseInt(parts[2]));
					}
					break;
				case ACTION_USE_LEADER:
					if (_remoteController) {
						_remoteController.receiveUseLeader();
					}
					break;
				case ACTION_PASS_TURN:
					if (_remoteController) {
						_remoteController.receivePassTurn();
					}
					break;
				case ACTION_MULLIGAN_ACCEPT:
					if (parts.length >= 2) {
						_pendingMulliganAcceptId = parseInt(parts[1]);
					}
					break;
				case ACTION_MULLIGAN_DONE:
					_pendingMulliganDone = true;
					break;
				case ACTION_COIN_CHOICE:
					if (parts.length >= 2) {
						_pendingCoinChoice = parseInt(parts[1]);
					}
					break;
				case ACTION_QUIT_GAME:
					_pendingQuit = true;
					break;
				case ACTION_PLAY_GLOBAL:
					if (parts.length >= 2 && _remoteController) {
						var globalFallback:int = parts.length >= 3 ? parseInt(parts[2]) : -1;
						_remoteController.receivePlayGlobalEffect(parseInt(parts[1]), globalFallback);
					}
					break;
				case ACTION_NURSE_CHOICE:
					if (parts.length >= 2) {
						_pendingNurseChoiceId = parseInt(parts[1]);
					}
					break;
				case "DEBUG_HAND":
					debugOpponentHand();
					break;
			}
		}
		
		// --- mulligan / coin polling ---
		
		public function hasPendingMulliganAccept():Boolean {
			return _pendingMulliganAcceptId >= 0;
		}
		
		public function popPendingMulliganAcceptId():int {
			var id:int = _pendingMulliganAcceptId;
			_pendingMulliganAcceptId = -1;
			return id;
		}
		
		public function hasPendingMulliganDone():Boolean {
			return _pendingMulliganDone;
		}
		
		public function popPendingMulliganDone():Boolean {
			var val:Boolean = _pendingMulliganDone;
			_pendingMulliganDone = false;
			return val;
		}
		
		public function hasPendingCoinChoice():Boolean {
			return _pendingCoinChoice >= 0;
		}
		
		public function popPendingCoinChoice():int {
			var val:int = _pendingCoinChoice;
			_pendingCoinChoice = -1;
			return val;
		}
		
		// --- internal ---
		
		private function send(msg:String):void {
			_sendSeq++;
			if (_sendMessageFunc != null) {
				// Append sequence suffix so repeated actions produce unique strings
				_sendMessageFunc(msg + "#" + _sendSeq);
			}
		}

		private function debugOpponentHand():void {
			var cards:Vector.<CardInstance> = CardManager.getInstance().getCardInstanceList(CardManager.CARD_LIST_LOC_HAND, CardManager.PLAYER_2);
			trace("GFX [MP] === OPPONENT HAND (" + cards.length + " cards) ===");
			for (var i:int = 0; i < cards.length; i++) {
				trace("GFX [MP]   id:" + cards[i].instanceId + " template:" + cards[i].templateId + " power:" + cards[i].templateRef.power + " " + cards[i].templateRef);
			}
			trace("GFX [MP] === Slots: 3=melee, 4=ranged, 5=siege ===");
		}
	}
}
