package io.openvault.app.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Fingerprint
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.KeyboardDoubleArrowRight
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.openvault.app.core.crypto.TotpEngine
import io.openvault.app.core.crypto.VaultItem
import io.openvault.app.core.crypto.WatchtowerReport
import io.openvault.app.core.security.HomeSectionPref
import io.openvault.app.core.security.HomeSectionType
import io.openvault.app.ui.components.CategoryIconBadge
import io.openvault.app.ui.components.GlassStyle
import io.openvault.app.ui.components.HomeGreetingTopBar
import io.openvault.app.ui.components.ItemIconTile
import io.openvault.app.ui.components.OnePassCard
import io.openvault.app.ui.components.OnePassGlassSurface
import io.openvault.app.ui.components.OnePassItemRow
import io.openvault.app.ui.components.OpenVaultAmbientBackdrop
import io.openvault.app.ui.components.TotpInlineCountdown
import io.openvault.app.ui.components.TrackFabScrollEffect
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings
import io.openvault.app.ui.theme.OpenVaultMonoFontFamily
import kotlinx.coroutines.delay
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Redesigned Home Screen (Frames 10, 12, 15):
 * - Ambient gradient + dot grid backdrop
 * - 3-part Greeting top bar (Search left, "Xin Chào, <Name>" center, Avatar dropdown right)
 * - Swipe left -> right opens Search Mode; swipe right -> left opens Settings/Account
 * - User-customizable ordered sections: Summary Card (Gauge + Weak/Reused + 2FA/Passkeys),
 *   Pinned 2FA, Profile, Favorites, Recently Created, Frequently Used
 * - Tonal "Tùy chỉnh" button at bottom opening the Customize Home bottom sheet
 */
@Composable
fun HomeScreen(
    email: String,
    items: List<VaultItem>,
    homeSections: List<HomeSectionPref>,
    watchtowerReport: WatchtowerReport,
    usageCounts: Map<String, Int>,
    selectedItemId: String? = null,
    onFabExpandedChange: (Boolean) -> Unit = {},
    onOpenSearch: () -> Unit,
    onOpenAccounts: () -> Unit,
    onOpenProfile: () -> Unit,
    onOpenCustomizeHome: () -> Unit,
    onOpenWatchtower: () -> Unit,
    onOpenTotpHub: () -> Unit,
    onOpenNewItem: () -> Unit,
    onSelectItem: (VaultItem) -> Unit,
    onCopyTotp: (title: String, code: String) -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current

    var sectionExpansionOverrides by remember { mutableStateOf<Map<HomeSectionType, Boolean>>(emptyMap()) }
    val listState = rememberLazyListState()

    var nowSec by remember { mutableLongStateOf(System.currentTimeMillis() / 1000L) }
    LaunchedEffect(items) {
        if (items.any { !it.isDeleted && it.hasTotp }) {
            while (true) {
                nowSec = System.currentTimeMillis() / 1000L
                delay(1000L)
            }
        }
    }

    val activeItems = remember(items) { items.filter { !it.isDeleted } }
    val totpCount = remember(activeItems) { activeItems.count { it.hasTotp } }
    val passkeyCount = remember(activeItems) { activeItems.count { it.hasPasskeys } }
    val pinnedTotpItems = remember(activeItems) { activeItems.filter { it.hasTotp }.take(8) }
    val favoriteItems = remember(activeItems) { activeItems.filter { it.favorite } }
    val recentItems = remember(activeItems) {
        activeItems.sortedByDescending { it.revisionDate ?: it.creationDate ?: "" }.take(12)
    }
    val frequentItems = remember(activeItems, usageCounts) {
        activeItems
            .filter { (usageCounts[it.id] ?: 0) > 0 }
            .sortedByDescending { usageCounts[it.id] ?: 0 }
            .take(8)
    }

    // Default expansion: first visible non-empty collapsible section starts expanded
    val firstExpandedSection = remember(homeSections, favoriteItems.size, frequentItems.size) {
        homeSections
            .filter { it.visible }
            .mapNotNull { it.toTypeOrNull() }
            .firstOrNull { type ->
                when (type) {
                    HomeSectionType.FAVORITES -> favoriteItems.isNotEmpty()
                    HomeSectionType.RECENT -> true
                    HomeSectionType.FREQUENT -> frequentItems.isNotEmpty()
                    HomeSectionType.SUMMARY_CARD, HomeSectionType.PINNED_TOTP, HomeSectionType.PROFILE -> false
                }
            }
    }

    val favoritesExpanded = sectionExpansionOverrides[HomeSectionType.FAVORITES]
        ?: (firstExpandedSection == HomeSectionType.FAVORITES)
    val recentExpanded = sectionExpansionOverrides[HomeSectionType.RECENT]
        ?: (firstExpandedSection == HomeSectionType.RECENT)
    val frequentExpanded = sectionExpansionOverrides[HomeSectionType.FREQUENT]
        ?: (firstExpandedSection == HomeSectionType.FREQUENT)

    TrackFabScrollEffect(listState = listState, onExpandedChange = onFabExpandedChange)

    val bottomInset = if (fold.isTwoPane) 28.dp else 118.dp

    Box(modifier = Modifier.fillMaxSize()) {
        OpenVaultAmbientBackdrop(showDotGrid = true) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .statusBarsPadding(),
            ) {
                HomeGreetingTopBar(
                    email = email,
                    onSearchActivated = onOpenSearch,
                    onOpenAccounts = onOpenAccounts,
                )

                Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.TopCenter,
                ) {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier
                            .widthIn(max = 680.dp)
                            .fillMaxSize(),
                        contentPadding = PaddingValues(
                            start = fold.horizontalPadding,
                            end = fold.horizontalPadding,
                            top = 8.dp,
                            bottom = bottomInset,
                        ),
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        homeSections.filter { it.visible }.forEach { pref ->
                            when (pref.toTypeOrNull()) {
                                HomeSectionType.SUMMARY_CARD -> {
                                    item(key = "section_summary_card") {
                                        HomeSummaryCard(
                                            report = watchtowerReport,
                                            totpCount = totpCount,
                                            passkeyCount = passkeyCount,
                                            onOpenWatchtower = onOpenWatchtower,
                                            onOpenTotpHub = onOpenTotpHub,
                                        )
                                    }
                                }

                                HomeSectionType.PINNED_TOTP -> {
                                    if (pinnedTotpItems.isNotEmpty()) {
                                        item(key = "section_totp") {
                                            val cardWidth = if (fold.isNarrowCover) 190.dp else 212.dp
                                            Row(
                                                modifier = Modifier
                                                    .fillMaxWidth()
                                                    .horizontalScroll(rememberScrollState()),
                                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                                            ) {
                                                pinnedTotpItems.forEach { item ->
                                                    val totp = remember(item.login?.totp, nowSec) {
                                                        item.login?.totp?.let { TotpEngine.generateFromInput(it, nowSec) }
                                                    }
                                                    if (totp != null) {
                                                        val dotFormatted = if (totp.code.length == 6) {
                                                            "${totp.code.substring(0, 3)} · ${totp.code.substring(3)}"
                                                        } else {
                                                            totp.formattedCode
                                                        }
                                                        OnePassCard(
                                                            modifier = Modifier.width(if (fold.isNarrowCover) 190.dp else 208.dp),
                                                            cornerRadius = 16.dp,
                                                            backgroundColor = c.surface,
                                                            borderColor = c.cardBorder,
                                                            padding = PaddingValues(14.dp),
                                                            onClick = { onCopyTotp(item.name, totp.code) },
                                                        ) {
                                                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                                                Row(
                                                                    verticalAlignment = Alignment.CenterVertically,
                                                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                                                ) {
                                                                    ItemIconTile(
                                                                        title = item.name,
                                                                        type = item.type,
                                                                        size = 26.dp,
                                                                        secureNoteType = item.secureNoteType,
                                                                        customIconBase64 = item.customIconBase64,
                                                                        websiteUrl = item.primaryWebsiteUrl,
                                                                    )
                                                                    Text(
                                                                        text = item.name,
                                                                        color = c.textPrimary,
                                                                        fontSize = 15.sp,
                                                                        fontWeight = FontWeight.SemiBold,
                                                                        maxLines = 1,
                                                                        overflow = TextOverflow.Ellipsis,
                                                                    )
                                                                }
                                                                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                                    Text(
                                                                        text = s.oneTimePassword,
                                                                        color = c.fieldLabel,
                                                                        fontSize = 12.5.sp,
                                                                        fontWeight = FontWeight.Medium,
                                                                    )
                                                                    Row(
                                                                        modifier = Modifier.fillMaxWidth(),
                                                                        horizontalArrangement = Arrangement.SpaceBetween,
                                                                        verticalAlignment = Alignment.CenterVertically,
                                                                    ) {
                                                                        Text(
                                                                            text = dotFormatted,
                                                                            color = c.textPrimary,
                                                                            fontFamily = OpenVaultMonoFontFamily,
                                                                            fontSize = 18.sp,
                                                                            fontWeight = FontWeight.SemiBold,
                                                                        )
                                                                        TotpInlineCountdown(totp = totp)
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                HomeSectionType.PROFILE -> {
                                    item(key = "section_profile") {
                                        OnePassGlassSurface(
                                            modifier = Modifier.fillMaxWidth(),
                                            shape = RoundedCornerShape(16.dp),
                                            style = GlassStyle.SURFACE,
                                            tintColor = c.surfaceGlass,
                                            padding = PaddingValues(horizontal = 16.dp, vertical = 15.dp),
                                            onClick = onOpenProfile,
                                        ) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(14.dp),
                                            ) {
                                                CategoryIconBadge(
                                                    icon = Icons.Rounded.Person,
                                                    tint = c.accentButtonBg,
                                                    background = Color.White,
                                                    size = 38.dp,
                                                    circular = true,
                                                )
                                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                    Text(
                                                        text = s.profile,
                                                        color = c.textPrimary,
                                                        fontSize = 17.sp,
                                                        fontWeight = FontWeight.SemiBold,
                                                    )
                                                    Text(
                                                        text = s.profileSubtitle,
                                                        color = c.textSecondary,
                                                        fontSize = 14.sp,
                                                        maxLines = 2,
                                                        overflow = TextOverflow.Ellipsis,
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }

                                HomeSectionType.FAVORITES -> {
                                    if (favoriteItems.isNotEmpty()) {
                                        item(key = "section_favorites") {
                                            CollapsibleHomeSectionCard(
                                                title = s.favorites,
                                                icon = Icons.Rounded.Star,
                                                iconTint = Color(0xFF1F1604),
                                                iconBg = c.warning,
                                                expanded = favoritesExpanded,
                                                onToggleExpand = {
                                                    sectionExpansionOverrides = sectionExpansionOverrides + (
                                                        HomeSectionType.FAVORITES to !favoritesExpanded
                                                    )
                                                },
                                                items = favoriteItems,
                                                selectedItemId = if (fold.isTwoPane) selectedItemId else null,
                                                onSelectItem = onSelectItem,
                                            )
                                        }
                                    }
                                }

                                HomeSectionType.RECENT -> {
                                    item(key = "section_recent") {
                                        CollapsibleHomeSectionCard(
                                            title = s.recentlyCreated,
                                            icon = Icons.Rounded.History,
                                            iconTint = Color(0xFF07233B),
                                            iconBg = Color(0xFF60B8FF),
                                            expanded = recentExpanded,
                                            onToggleExpand = {
                                                sectionExpansionOverrides = sectionExpansionOverrides + (
                                                    HomeSectionType.RECENT to !recentExpanded
                                                )
                                            },
                                            items = recentItems,
                                            selectedItemId = if (fold.isTwoPane) selectedItemId else null,
                                            onSelectItem = onSelectItem,
                                            emptyContent = {
                                                Row(
                                                    modifier = Modifier
                                                        .fillMaxWidth()
                                                        .clickable(onClick = onOpenNewItem)
                                                        .padding(horizontal = 16.dp, vertical = 14.dp),
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                                                ) {
                                                    Icon(Icons.Rounded.AutoFixHigh, contentDescription = null, tint = c.accent)
                                                    Text(
                                                        text = s.emptyHomeHint,
                                                        color = c.textSecondary,
                                                        fontSize = 14.5.sp,
                                                    )
                                                }
                                            },
                                        )
                                    }
                                }

                                HomeSectionType.FREQUENT -> {
                                    if (frequentItems.isNotEmpty()) {
                                        item(key = "section_frequent") {
                                            CollapsibleHomeSectionCard(
                                                title = s.frequentlyUsed,
                                                icon = Icons.Rounded.KeyboardDoubleArrowRight,
                                                iconTint = Color(0xFF052E16),
                                                iconBg = c.success,
                                                expanded = frequentExpanded,
                                                onToggleExpand = {
                                                    sectionExpansionOverrides = sectionExpansionOverrides + (
                                                        HomeSectionType.FREQUENT to !frequentExpanded
                                                    )
                                                },
                                                items = frequentItems,
                                                selectedItemId = if (fold.isTwoPane) selectedItemId else null,
                                                onSelectItem = onSelectItem,
                                            )
                                        }
                                    }
                                }

                                null -> Unit
                            }
                        }

                        // Tonal Customize Button matching Figma Frame 10 (153:9342)
                        item(key = "btn_customize") {
                            Surface(
                                onClick = onOpenCustomizeHome,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(49.dp),
                                shape = RoundedCornerShape(12.dp),
                                color = c.tonalButtonBg,
                                border = BorderStroke(1.dp, c.tonalButtonBorder),
                            ) {
                                Box(
                                    modifier = Modifier.fillMaxSize(),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Text(
                                        text = s.customize,
                                        color = c.accent,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HomeSummaryCard(
    report: WatchtowerReport,
    totpCount: Int,
    passkeyCount: Int,
    onOpenWatchtower: () -> Unit,
    onOpenTotpHub: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current

    val targetScore = (report.score * 10).coerceIn(0, 1000)
    val animatedProgress = remember { Animatable(0f) }
    LaunchedEffect(targetScore) {
        animatedProgress.animateTo(
            targetValue = (targetScore / 1000f).coerceIn(0f, 1f),
            animationSpec = tween(durationMillis = 850, easing = FastOutSlowInEasing),
        )
    }

    val displayedScore = (animatedProgress.value * 1000f).roundToInt()
    val ratingLabel = when {
        targetScore >= 850 -> s.ratingFantastic
        targetScore >= 700 -> s.ratingVeryGood
        targetScore >= 500 -> s.ratingGood
        else -> s.ratingNeedsWork
    }
    val ratingColor = when {
        targetScore >= 850 -> c.success
        targetScore >= 700 -> Color(0xFF38BDF8)
        targetScore >= 500 -> c.warning
        else -> c.danger
    }

    val weakCount = report.weakItems.size
    val reusedCount = report.reusedItems.size
    val issueCount = weakCount + reusedCount

    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (fold.isNarrowCover) 14.dp else 17.dp),
    ) {
        val arcOuterDiameter = if (fold.isNarrowCover) 142.dp else 156.dp
        val strokeWidthDp = if (fold.isNarrowCover) 10.dp else 11.5.dp
        val ringRadiusDp = (arcOuterDiameter - strokeWidthDp) / 2f
        val outerVisualRadiusDp = arcOuterDiameter / 2f
        val boxWidth = arcOuterDiameter + 4.dp
        val boxHeight = if (fold.isNarrowCover) 118.dp else 132.dp

        Box(
            modifier = Modifier
                .padding(top = 8.dp)
                .size(width = boxWidth, height = boxHeight)
                .clip(RoundedCornerShape(18.dp))
                .clickable(onClick = onOpenWatchtower),
        ) {
            Canvas(modifier = Modifier.fillMaxSize()) {
                val strokeW = strokeWidthDp.toPx()
                val ringRadius = ringRadiusDp.toPx()
                val outerVisualRadius = outerVisualRadiusDp.toPx()
                val gaugeCenter = Offset(x = size.width / 2f, y = outerVisualRadius + 2.dp.toPx())
                val diameter = ringRadius * 2f
                val topLeft = Offset(gaugeCenter.x - ringRadius, gaugeCenter.y - ringRadius)
                val arcSize = Size(diameter, diameter)
                val startDeg = 150f
                val totalSweep = 240f

                drawArc(
                    color = if (c.isDark) Color(0xFF23262F) else Color(0xFFE2E6EE),
                    startAngle = startDeg,
                    sweepAngle = totalSweep,
                    useCenter = false,
                    topLeft = topLeft,
                    size = arcSize,
                    style = Stroke(width = strokeW, cap = StrokeCap.Round),
                )

                val activeSweep = (totalSweep * animatedProgress.value).coerceAtLeast(if (targetScore > 0) 6f else 0f)
                if (activeSweep > 0f) {
                    drawArc(
                        brush = Brush.horizontalGradient(
                            colors = listOf(
                                Color(0xFF22C55E),
                                Color(0xFF34D399),
                                Color(0xFF22D3EE),
                                Color(0xFF3B82F6),
                            ),
                            startX = topLeft.x,
                            endX = topLeft.x + diameter,
                        ),
                        startAngle = startDeg,
                        sweepAngle = activeSweep,
                        useCenter = false,
                        topLeft = topLeft,
                        size = arcSize,
                        style = Stroke(width = strokeW, cap = StrokeCap.Round),
                    )
                }

                // 24 radial tick marks inside the ring (matching Frame 10 Figma)
                val tickOuter = ringRadius - strokeW * 0.72f
                val tickInner = tickOuter - 5.5.dp.toPx()
                val tickCount = 24
                val activeTickColor = Color(0xFF22D3EE).copy(alpha = 0.78f)
                val inactiveTickColor = c.textMuted.copy(alpha = 0.35f)
                for (i in 0..tickCount) {
                    val deg = startDeg + (totalSweep * i / tickCount)
                    val isTickActive = (deg - startDeg) <= activeSweep
                    val rad = Math.toRadians(deg.toDouble())
                    drawLine(
                        color = if (isTickActive) activeTickColor else inactiveTickColor,
                        start = Offset(
                            x = gaugeCenter.x + (tickInner * cos(rad)).toFloat(),
                            y = gaugeCenter.y + (tickInner * sin(rad)).toFloat(),
                        ),
                        end = Offset(
                            x = gaugeCenter.x + (tickOuter * cos(rad)).toFloat(),
                            y = gaugeCenter.y + (tickOuter * sin(rad)).toFloat(),
                        ),
                        strokeWidth = 1.4.dp.toPx(),
                        cap = StrokeCap.Round,
                    )
                }

                // Small cyan indicator triangle centered above score
                val triY = gaugeCenter.y - ringRadius * 0.48f
                val tri = Path().apply {
                    moveTo(gaugeCenter.x, triY - 4.dp.toPx())
                    lineTo(gaugeCenter.x - 4.dp.toPx(), triY + 2.5.dp.toPx())
                    lineTo(gaugeCenter.x + 4.dp.toPx(), triY + 2.5.dp.toPx())
                    close()
                }
                drawPath(tri, color = Color(0xFF22D3EE))
            }

            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(if (fold.isNarrowCover) 8.dp else 10.dp),
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .padding(top = if (fold.isNarrowCover) 40.dp else 46.dp),
            ) {
                Text(
                    text = "$displayedScore",
                    color = c.textPrimary,
                    fontSize = if (fold.isNarrowCover) 38.sp else 44.sp,
                    lineHeight = if (fold.isNarrowCover) 44.sp else 52.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.5).sp,
                )
                Text(
                    text = ratingLabel,
                    color = ratingColor,
                    fontSize = if (fold.isNarrowCover) 11.sp else 12.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = if (fold.isNarrowCover) 2.2.sp else 2.6.sp,
                )
            }
        }

        // Two compact stat cards under gauge matching Frame 10 (18dp gap)
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(if (fold.isNarrowCover) 10.dp else 18.dp),
        ) {
            SummaryStatCard(
                modifier = Modifier.weight(1f),
                icon = Icons.Rounded.Lock,
                iconTint = c.danger,
                iconBg = c.dangerSoft,
                title = "$issueCount ${s.weakAndReusedLabel}",
                subtitle = "$weakCount ${s.weakShort} · $reusedCount ${s.reusedShort}",
                onClick = onOpenWatchtower,
            )
            SummaryStatCard(
                modifier = Modifier.weight(1f),
                icon = Icons.Rounded.Fingerprint,
                iconTint = c.accent,
                iconBg = c.accentSoft,
                title = s.twoFaAndPasskeysLabel,
                subtitle = "$totpCount TOTP · $passkeyCount ${s.passkeysShort}",
                onClick = onOpenTotpHub,
            )
        }
    }
}

@Composable
private fun SummaryStatCard(
    modifier: Modifier = Modifier,
    icon: ImageVector,
    iconTint: Color,
    iconBg: Color,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    OnePassGlassSurface(
        modifier = modifier.heightIn(min = 88.dp),
        shape = RoundedCornerShape(16.dp),
        style = GlassStyle.SURFACE,
        tintColor = c.surfaceGlass,
        padding = PaddingValues(start = 18.dp, end = 12.dp, top = 10.dp, bottom = 10.dp),
        onClick = onClick,
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Box(
                modifier = Modifier
                    .size(26.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(iconBg),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = iconTint,
                    modifier = Modifier.size(14.dp),
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = title,
                    color = c.textPrimary,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = subtitle,
                    color = c.textSecondary,
                    fontSize = 10.5.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun CollapsibleHomeSectionCard(
    title: String,
    icon: ImageVector,
    iconTint: Color,
    iconBg: Color,
    expanded: Boolean,
    onToggleExpand: () -> Unit,
    items: List<VaultItem>,
    selectedItemId: String?,
    onSelectItem: (VaultItem) -> Unit,
    emptyContent: (@Composable () -> Unit)? = null,
) {
    val c = LocalOpenVaultColors.current
    OnePassGlassSurface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        style = GlassStyle.SURFACE,
        tintColor = c.surfaceGlass,
        padding = PaddingValues(vertical = 4.dp),
    ) {
        Column {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onToggleExpand)
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                CategoryIconBadge(
                    icon = icon,
                    tint = iconTint,
                    background = iconBg,
                    size = 38.dp,
                    circular = true,
                )
                Text(
                    text = title,
                    color = c.textPrimary,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                Icon(
                    imageVector = if (expanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                    contentDescription = null,
                    tint = c.textSecondary,
                    modifier = Modifier.size(22.dp),
                )
            }

            AnimatedVisibility(visible = expanded) {
                if (items.isEmpty() && emptyContent != null) {
                    Column {
                        HorizontalDivider(color = c.divider, thickness = 0.6.dp)
                        emptyContent()
                    }
                } else {
                    Column(modifier = Modifier.padding(bottom = 4.dp)) {
                        HorizontalDivider(
                            color = c.divider,
                            thickness = 0.6.dp,
                            modifier = Modifier.padding(horizontal = 16.dp),
                        )
                        items.forEachIndexed { idx, item ->
                            OnePassItemRow(
                                item = item,
                                showFavoriteBadge = true,
                                selected = item.id == selectedItemId,
                                onClick = { onSelectItem(item) },
                            )
                            if (idx < items.lastIndex) {
                                HorizontalDivider(
                                    color = c.divider,
                                    thickness = 0.6.dp,
                                    modifier = Modifier.padding(horizontal = 16.dp),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
