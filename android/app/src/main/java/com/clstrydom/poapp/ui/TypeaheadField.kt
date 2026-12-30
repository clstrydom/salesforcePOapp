package com.clstrydom.poapp.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp

private const val MATCH_LIMIT = 7

/** Items containing every word of [query], in their original order. */
fun <T> searchItems(items: List<T>, query: String, text: (T) -> String): List<T> {
    val words = query.lowercase().split(" ").filter { it.isNotEmpty() }
    return items.filter { item -> text(item).lowercase().let { t -> words.all { it in t } } }
}

/**
 * A search box with a short list of matches under it, for picking one item
 * from a long list. Once chosen, the item shows as a row with a clear button.
 */
@Composable
fun <T> TypeaheadField(
    label: String,
    items: List<T>,
    selected: T?,
    onSelect: (T?) -> Unit,
    /** Text the search runs against (name, code, city...). */
    searchText: (T) -> String,
    title: (T) -> String,
    subtitle: (T) -> String?,
) {
    var query by rememberSaveable { mutableStateOf("") }
    var focused by remember { mutableStateOf(false) }
    val focus = LocalFocusManager.current

    fun choose(item: T) {
        onSelect(item)
        query = ""
        focused = false
        focus.clearFocus()
    }

    if (selected != null) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            ItemText(title(selected), subtitle(selected), Modifier.weight(1f))
            IconButton({ onSelect(null) }) { Icon(Icons.Outlined.Close, "Clear ${title(selected)}") }
        }
        return
    }

    Column {
        val matches = searchItems(items, query, searchText)
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            label = { Text(label) },
            leadingIcon = { Icon(Icons.Outlined.Search, null) },
            singleLine = true,
            keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = {
                // The keyboard's search key picks the top match, but only for something typed.
                if (query.isNotBlank()) matches.firstOrNull()?.let(::choose)
            }),
            modifier = Modifier.fillMaxWidth().onFocusChanged { focused = it.isFocused },
        )
        if (focused || query.isNotEmpty()) {
            matches.take(MATCH_LIMIT).forEach { item ->
                ItemText(
                    title(item), subtitle(item),
                    Modifier.fillMaxWidth().clickable { choose(item) }.padding(horizontal = 8.dp, vertical = 10.dp),
                )
                HorizontalDivider()
            }
            val more = matches.size - MATCH_LIMIT
            val hint = when {
                matches.isEmpty() -> "No matches"
                more > 0 -> "$more more. Keep typing to narrow down."
                else -> null
            }
            if (hint != null) Text(
                hint, Modifier.padding(8.dp),
                color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall,
            )
        }
    }
}

@Composable
private fun ItemText(title: String, subtitle: String?, modifier: Modifier = Modifier) = Column(modifier) {
    Text(title, style = MaterialTheme.typography.bodyLarge)
    if (subtitle != null) Text(
        subtitle, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall,
    )
}
