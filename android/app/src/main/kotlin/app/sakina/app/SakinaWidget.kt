package app.sakina.app

import android.content.Context

/** Widget 1 «الصلاة الجاية». Keeps its old class name so widgets already on people's screens carry on. */
class SakinaWidget : ArtWidget(HomeWidgets.Kind.NEXT) {
    companion object {
        const val ACTION_REFRESH = "app.sakina.app.WIDGET_REFRESH"
        private const val PREFS = "sakina_widget"

        /** The older next-prayer list (still sent by the app); the drawing reads the full data. */
        fun save(context: Context, json: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("data", json).apply()
            HomeWidgets.refreshAll(context)
        }

        fun refreshAll(context: Context) = HomeWidgets.refreshAll(context)
    }
}
