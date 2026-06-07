const functions = require('firebase-functions');
const admin = require('firebase-admin');

admin.initializeApp();

exports.sendMessageNotification = functions.firestore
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

    const payload = {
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
      console.error('Notification send failed', error);
    }
  });
