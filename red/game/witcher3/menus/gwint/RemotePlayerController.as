package red.game.witcher3.menus.gwint
{
	import flash.events.TimerEvent;
	import flash.utils.Timer;
	
	public class RemotePlayerController extends BasePlayerController
	{
		private var _pendingTransaction:CardTransaction = null;
		private var _pendingPass:Boolean = false;
		private var _waitingForTimer:Boolean = false;
		private var _waitingTimer:Timer;
		
		function RemotePlayerController() {
			super();
			
			_stateMachine.AddState("Idle", state_begin_Idle, null, state_end_Idle);
			_stateMachine.AddState("WaitingForInput", state_begin_Waiting, state_update_Waiting, null);
			_stateMachine.AddState("SendingCardToTransaction", state_begin_SendingCard, state_update_SendingCard, null);
			_stateMachine.AddState("DelayBetweenActions", state_begin_DelayAction, state_update_DelayAction, null);
			_stateMachine.AddState("ApplyingCard", state_begin_ApplyingCard, state_update_ApplyingCard, null);
		}
		
		override public function startTurn():void {
			if (currentRoundStatus == BasePlayerController.ROUND_PLAYER_STATUS_DONE) {
				return;
			}
			
			super.startTurn();
			_stateMachine.ChangeState("WaitingForInput");
		}
		
		public function receivePlayCard(cardInstanceId:int, targetSlotId:int, targetPlayerId:int, fallbackTemplateId:int = -1):void {
			trace("GFX [REMOTE] receivePlayCard id:" + cardInstanceId + " slot:" + targetSlotId + " player:" + targetPlayerId + " state:" + _stateMachine.currentState);
			var cardInstance:CardInstance = CardManager.getInstance().getCardInstance(cardInstanceId);

			// Fallback: if instance ID doesn't match (possibly due to desync), find a card
			// in the remote player's hand with the same template.
			if (!cardInstance && fallbackTemplateId >= 0) {
				var hand:Vector.<CardInstance> = CardManager.getInstance().getCardInstanceList(CardManager.CARD_LIST_LOC_HAND, playerID);
				for (var i:int = 0; i < hand.length; i++) {
					if (hand[i].templateId == fallbackTemplateId) {
						cardInstance = hand[i];
						trace("GFX [REMOTE] fallback by template id=" + fallbackTemplateId + " found instance=" + cardInstance.instanceId);
						break;
					}
				}
			}

			if (!cardInstance) {
				trace("GFX [REMOTE] ERROR: card not found: " + cardInstanceId + " template:" + fallbackTemplateId);
				return;
			}

			_pendingTransaction = new CardTransaction();
			_pendingTransaction.sourceCardInstanceRef = cardInstance;
			_pendingTransaction.targetSlotID = targetSlotId;
			_pendingTransaction.targetPlayerID = targetPlayerId;
		}
		
		public function receivePlayGlobalEffect(cardInstanceId:int, fallbackTemplateId:int = -1):void {
			trace("GFX [REMOTE] receivePlayGlobalEffect id:" + cardInstanceId + " state:" + _stateMachine.currentState);
			var cardInstance:CardInstance = CardManager.getInstance().getCardInstance(cardInstanceId);

			if (!cardInstance && fallbackTemplateId >= 0) {
				var hand:Vector.<CardInstance> = CardManager.getInstance().getCardInstanceList(CardManager.CARD_LIST_LOC_HAND, playerID);
				for (var i:int = 0; i < hand.length; i++) {
					if (hand[i].templateId == fallbackTemplateId) {
						cardInstance = hand[i];
						break;
					}
				}
			}

			if (!cardInstance) return;

			_pendingTransaction = new CardTransaction();
			_pendingTransaction.sourceCardInstanceRef = cardInstance;
			_pendingTransaction.targetSlotID = CardManager.CARD_LIST_LOC_INVALID;
			_pendingTransaction.targetPlayerID = playerID;
			_pendingTransaction.targetCardInstanceRef = null;
		}

		public function receivePlayCardOnCard(cardInstanceId:int, targetCardInstanceId:int):void {
			var sourceCard:CardInstance = CardManager.getInstance().getCardInstance(cardInstanceId);
			var targetCard:CardInstance = CardManager.getInstance().getCardInstance(targetCardInstanceId);
			if (!sourceCard || !targetCard) return;
			
			_pendingTransaction = new CardTransaction();
			_pendingTransaction.sourceCardInstanceRef = sourceCard;
			_pendingTransaction.targetSlotID = CardManager.CARD_LIST_LOC_INVALID;
			_pendingTransaction.targetPlayerID = playerID;
			_pendingTransaction.targetCardInstanceRef = targetCard;
		}
		
		public function receiveUseLeader():void {
			var leaderCard:CardLeaderInstance = CardManager.getInstance().getCardLeader(playerID);
			if (!leaderCard) return;
			
			_pendingTransaction = new CardTransaction();
			_pendingTransaction.sourceCardInstanceRef = leaderCard;
			_pendingTransaction.targetSlotID = CardManager.CARD_LIST_LOC_INVALID;
			_pendingTransaction.targetPlayerID = playerID;
		}
		
		public function forceTurnEnd():void {
			_turnOver = true;
			_pendingTransaction = null;
			_stateMachine.ChangeState("Idle");
		}

		public function receivePassTurn():void {
			trace("GFX [REMOTE] receivePassTurn state:" + _stateMachine.currentState);
			_pendingPass = true;
		}
		
		protected function state_begin_Idle():void {
			_turnOver = true;
			_pendingTransaction = null;
			_pendingPass = false;
			
			if (CardManager.getInstance().getCardInstanceList(CardManager.CARD_LIST_LOC_HAND, playerID).length == 0
				&& CardManager.getInstance().getCardLeader(playerID) != null
				&& !CardManager.getInstance().getCardLeader(playerID).canBeUsed)
			{
				currentRoundStatus = BasePlayerController.ROUND_PLAYER_STATUS_DONE;
			}
			
			if (_boardRenderer) {
				_boardRenderer.getCardHolder(CardManager.CARD_LIST_LOC_LEADER, playerID).updateLeaderStatus(false);
			}
		}
		
		protected function state_end_Idle():void {
			if (_boardRenderer) {
				_boardRenderer.getCardHolder(CardManager.CARD_LIST_LOC_LEADER, playerID).updateLeaderStatus(true);
			}
		}
		
		protected function state_begin_Waiting():void {
		}
		
		protected function state_update_Waiting():void {
			if (_pendingPass) {
				_pendingPass = false;
				currentRoundStatus = BasePlayerController.ROUND_PLAYER_STATUS_DONE;
				_stateMachine.ChangeState("Idle");
				return;
			}
			
			if (_pendingTransaction != null) {
				_decidedCardTransaction = _pendingTransaction;
				_pendingTransaction = null;
				_stateMachine.ChangeState("SendingCardToTransaction");
			}
		}
		
		protected function state_begin_SendingCard():void {
			startCardTransaction(_decidedCardTransaction.sourceCardInstanceRef.instanceId);
		}
		
		protected function state_update_SendingCard():void {
			if (!CardTweenManager.getInstance().isAnyCardMoving()) {
				_stateMachine.ChangeState("DelayBetweenActions");
			}
		}
		
		protected function state_begin_DelayAction():void {
			_waitingForTimer = true;
			_waitingTimer = new Timer(800, 1);
			_waitingTimer.addEventListener(TimerEvent.TIMER_COMPLETE, onWaitingTimerEnded, false, 0, true);
			_waitingTimer.start();
		}
		
		protected function state_update_DelayAction():void {
			if (!_waitingForTimer) {
				_stateMachine.ChangeState("ApplyingCard");
			}
		}
		
		private function onWaitingTimerEnded(event:TimerEvent):void {
			_waitingForTimer = false;
			_waitingTimer = null;
		}
		
		override protected function state_update_ApplyingCard():void {
			if (!cardEffectApplying()) {
				_stateMachine.ChangeState("Idle");
			}
		}
	}
}
