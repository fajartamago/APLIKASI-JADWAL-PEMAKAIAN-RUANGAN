import * as admin from 'firebase-admin';
import { setGlobalOptions } from 'firebase-functions/v2';

if (!admin.apps.length) {
  admin.initializeApp();
}

setGlobalOptions({
  region: 'asia-southeast2',
  maxInstances: 10,
});

export {
  createUserByAdmin,
  updateUserByAdmin,
  resetUserPassword,
} from './users';

export {
  submitBooking,
  decideBooking,
  cancelBooking,
  finishBookingNow,
  blockSlot,
  unblockSlot,
} from './booking';

export { onBookingWrite } from './notify';
export { markFinished } from './scheduler';
