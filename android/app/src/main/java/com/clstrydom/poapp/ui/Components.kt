package com.clstrydom.poapp.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Save
import androidx.compose.material.icons.outlined.WarningAmber
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.clstrydom.poapp.data.PoStatus
import com.clstrydom.poapp.data.PurchaseOrder

/** Keeps lists and forms readable on tablets. */
val MaxContentWidth = 720.dp
fun Modifier.contentWidth() = widthIn(max = MaxContentWidth).fillMaxWidth()

@Composable
fun SectionCard(
    title: String? = null,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(modifier.contentWidth()) {
        if (title != null) SectionTitle(title)
        Card(
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLowest),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp), content = content)
        }
    }
}

@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) = Text(
    text,
    style = MaterialTheme.typography.titleSmall,
    color = MaterialTheme.colorScheme.onSurfaceVariant,
    modifier = modifier.padding(start = 4.dp, bottom = 6.dp).semantics { heading() },
)

@Composable
fun LabeledRow(label: String, value: String) = Row(
    Modifier.fillMaxWidth(),
    horizontalArrangement = Arrangement.spacedBy(16.dp),
) {
    Text(label, Modifier.weight(1f), color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
    Text(value, Modifier.weight(1.4f), textAlign = TextAlign.End, style = MaterialTheme.typography.bodyMedium)
}

@Composable
fun IconNote(icon: ImageVector, text: String, tone: Tone = Tone.Neutral, modifier: Modifier = Modifier) = Row(
    modifier,
    horizontalArrangement = Arrangement.spacedBy(8.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    Icon(icon, contentDescription = null, tint = tone.color, modifier = Modifier.size(18.dp))
    Text(text, color = tone.color, style = MaterialTheme.typography.bodySmall)
}

/** "Showing saved data from..." for screens reading the offline cache. */
@Composable
fun CachedNote(cachedAt: Long, modifier: Modifier = Modifier) =
    IconNote(Icons.Outlined.Save, "Showing saved data from ${Fmt.ago(cachedAt)}", modifier = modifier)

@Composable
fun ErrorCard(message: String, modifier: Modifier = Modifier, onRetry: (() -> Unit)? = null) = Card(
    colors = CardDefaults.cardColors(
        containerColor = MaterialTheme.colorScheme.errorContainer,
        contentColor = MaterialTheme.colorScheme.onErrorContainer,
    ),
    modifier = modifier.contentWidth(),
) {
    Row(
        Modifier.padding(start = 16.dp, top = 8.dp, bottom = 8.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(Icons.Outlined.WarningAmber, contentDescription = null)
        Text(message, Modifier.weight(1f).padding(vertical = 6.dp), style = MaterialTheme.typography.bodyMedium)
        if (onRetry != null) TextButton(onRetry) { Text("Retry") }
    }
}

@Composable
fun EmptyState(icon: ImageVector, title: String, text: String, modifier: Modifier = Modifier) = Column(
    modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 56.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(8.dp),
) {
    Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(44.dp))
    Text(title, style = MaterialTheme.typography.titleMedium)
    Text(text, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center, style = MaterialTheme.typography.bodyMedium)
}

@Composable
fun StatusBadge(status: String) {
    val color = when (PoStatus.of(status)) {
        PoStatus.Submitted -> Tone.Warning
        PoStatus.Approved -> Tone.Good
        PoStatus.Rejected -> Tone.Bad
        PoStatus.Ordered -> Tone.Info
        PoStatus.PartiallyReceived -> Tone.Teal
        PoStatus.Received -> Tone.Indigo
        PoStatus.Draft, PoStatus.Cancelled, null -> Tone.Neutral
    }.color
    Text(
        status,
        color = color,
        style = MaterialTheme.typography.labelMedium,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.background(color.copy(alpha = 0.13f), CircleShape).padding(horizontal = 10.dp, vertical = 3.dp),
    )
}

/** A PO in a list, with optional [actions] under it. */
@Composable
fun OrderCard(
    po: PurchaseOrder,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    actions: (@Composable () -> Unit)? = null,
) = Card(
    onClick = onClick,
    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLowest),
    modifier = modifier.contentWidth(),
) {
    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        TitleAmountRow(po.name, Fmt.money(po.totalAmount))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                po.supplierName ?: "No supplier",
                Modifier.weight(1f),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.bodyMedium,
            )
            StatusBadge(po.status)
        }
        po.doaTier?.let {
            Text(it, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
        }
        if (actions != null) {
            Spacer(Modifier.height(2.dp))
            HorizontalDivider()
            actions()
        }
    }
}

@Composable
fun TitleAmountRow(title: String, amount: String) = Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
    Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
    Text(amount, style = MaterialTheme.typography.titleMedium)
}
