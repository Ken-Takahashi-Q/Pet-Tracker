package work.highbridge.pettracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class PetTrackerWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val petId = widgetData.getString("pet_id", "") ?: ""
        val petName = widgetData.getString("pet_name", "Pet") ?: "Pet"
        val petCount = widgetData.getInt("pet_count", 0)
        val householdCount = widgetData.getInt("household_count", 0)
        val householdName = widgetData.getString("household_name", "Home") ?: "Home"
        val dateLabel = widgetData.getString("date_label", "Today") ?: "Today"
        val breakfastDone = widgetData.getBoolean("breakfast_done", false)
        val lunchDone = widgetData.getBoolean("lunch_done", false)
        val dinnerDone = widgetData.getBoolean("dinner_done", false)
        val snackCount = widgetData.getInt("snack_count", 0)
        val waterCount = widgetData.getInt("water_count", 0)
        val weightLabel = widgetData.getString("weight_label", "—") ?: "—"
        val labelBreakfast = widgetData.getString("label_breakfast", "Breakfast") ?: "Breakfast"
        val labelLunch = widgetData.getString("label_lunch", "Lunch") ?: "Lunch"
        val labelDinner = widgetData.getString("label_dinner", "Dinner") ?: "Dinner"
        val labelSnack = widgetData.getString("label_snack", "Snack") ?: "Snack"
        val labelWater = widgetData.getString("label_water", "Water") ?: "Water"
        val labelWeight = widgetData.getString("label_weight", "Weight") ?: "Weight"

        val inkColor = Color.parseColor("#2A241E")
        val doneColor = Color.parseColor("#2E8B6E")

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.pet_tracker_widget)

            views.setTextViewText(R.id.tv_date_label, dateLabel)
            views.setTextViewText(R.id.tv_pet_name, petName)
            views.setTextViewText(R.id.tv_household_name, householdName)
            views.setViewVisibility(
                R.id.btn_next_household,
                if (householdCount > 1) View.VISIBLE else View.GONE
            )
            views.setTextViewText(R.id.tv_breakfast_label, labelBreakfast)
            views.setTextViewText(R.id.tv_lunch_label, labelLunch)
            views.setTextViewText(R.id.tv_dinner_label, labelDinner)
            views.setTextViewText(R.id.tv_snack_label, labelSnack)
            views.setTextViewText(R.id.tv_water_label, labelWater)
            views.setTextViewText(R.id.tv_weight_label, labelWeight)
            views.setViewVisibility(
                R.id.btn_next_pet,
                if (petCount > 1) View.VISIBLE else View.GONE
            )

            fun bindMealTile(containerId: Int, valueId: Int, done: Boolean) {
                views.setTextViewText(valueId, if (done) "✓" else "—")
                views.setTextColor(valueId, if (done) doneColor else inkColor)
                views.setInt(
                    containerId,
                    "setBackgroundResource",
                    if (done) R.drawable.pet_widget_tile_done_bg else R.drawable.pet_widget_tile_bg
                )
            }

            bindMealTile(R.id.btn_breakfast, R.id.tv_breakfast_val, breakfastDone)
            bindMealTile(R.id.btn_lunch, R.id.tv_lunch_val, lunchDone)
            bindMealTile(R.id.btn_dinner, R.id.tv_dinner_val, dinnerDone)

            views.setTextViewText(R.id.tv_snack_val, snackCount.toString())
            views.setViewVisibility(
                R.id.btn_snack_dec,
                if (snackCount > 0) View.VISIBLE else View.GONE
            )

            views.setTextViewText(R.id.tv_water_val, waterCount.toString())
            views.setViewVisibility(
                R.id.btn_water_dec,
                if (waterCount > 0) View.VISIBLE else View.GONE
            )

            views.setTextViewText(R.id.tv_weight, weightLabel)

            // Tapping the header or weight tile opens the app.
            val openAppIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java
            )
            views.setOnClickPendingIntent(R.id.widget_header, openAppIntent)
            views.setOnClickPendingIntent(R.id.btn_weight, openAppIntent)

            fun bindAction(viewId: Int, actionType: String) {
                val uri = Uri.parse(
                    "pettracker://action?type=$actionType&petId=${Uri.encode(petId)}"
                )
                val pending = HomeWidgetBackgroundIntent.getBroadcast(context, uri)
                views.setOnClickPendingIntent(viewId, pending)
            }

            bindAction(R.id.btn_breakfast, "breakfast")
            bindAction(R.id.btn_lunch, "lunch")
            bindAction(R.id.btn_dinner, "dinner")
            bindAction(R.id.btn_snack, "snack")
            bindAction(R.id.btn_snack_dec, "snack_dec")
            bindAction(R.id.btn_water, "water")
            bindAction(R.id.btn_water_dec, "water_dec")
            bindAction(R.id.btn_next_pet, "next_pet")
            bindAction(R.id.btn_next_household, "next_household")
            if (petCount > 1) {
                bindAction(R.id.tv_pet_name, "next_pet")
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
