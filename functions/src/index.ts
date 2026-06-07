import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';

admin.initializeApp();

export const sendMessageNotification = functions.firestore
  .document('chats/{chatId}/messages/{messageId}')
  .onCreate(async (snap, context) => {
    const message = snap.data();
    const receiverId = message.receiverId;

    const userDoc = await admin.firestore().collection('users').doc(receiverId).get();
    const userData = userDoc.data();
    const fcmToken = userData?.fcmToken;

    if (!fcmToken) return;

    const senderDoc = await admin.firestore().collection('users').doc(message.senderId).get();
    const senderData = senderDoc.data();
    const senderName = senderData?.name || 'Someone';

    const payload: admin.messaging.MessagingPayload = {
      notification: {
        title: senderName,
        body: message.text || 'Sent an image',
        sound: 'default',
      },
      data: {
        chatId: context.params.chatId,
        senderId: message.senderId,
        type: message.type,
      },
    };

    try {
      await admin.messaging().sendToDevice(fcmToken, payload);
    } catch (error) {
      functions.logger.error('Notification send failed', error);
    }
  });
