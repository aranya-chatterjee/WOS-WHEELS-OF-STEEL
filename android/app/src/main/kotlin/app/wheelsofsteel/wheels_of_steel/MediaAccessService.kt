package app.wheelsofsteel.wheels_of_steel

import android.content.ComponentName
import android.service.notification.NotificationListenerService

/**
 * Exists only because Android ties media-session access to notification access.
 * It deliberately overrides none of the notification callbacks.
 */
class MediaAccessService : NotificationListenerService() {
    override fun onListenerConnected() = MediaBridge.start(applicationContext)

    override fun onListenerDisconnected() {
        MediaBridge.stop()
        // Android sometimes drops the service; ask for it back if still allowed.
        if (MediaBridge.hasAccess(this)) {
            requestRebind(ComponentName(this, MediaAccessService::class.java))
        }
    }
}
