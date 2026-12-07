package io.openvault.app.ui.components

import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.AccountBalance
import androidx.compose.material.icons.rounded.AccountBalanceWallet
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Api
import androidx.compose.material.icons.rounded.Badge
import androidx.compose.material.icons.rounded.CardMembership
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.CreditCard
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.DirectionsCar
import androidx.compose.material.icons.rounded.Dns
import androidx.compose.material.icons.rounded.Fingerprint
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Loyalty
import androidx.compose.material.icons.rounded.MedicalServices
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.QrCodeScanner
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.Terminal
import androidx.compose.material.icons.rounded.VpnKey
import androidx.compose.material.icons.rounded.Wifi
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.lerp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import io.openvault.app.R
import io.openvault.app.core.crypto.CipherType
import io.openvault.app.core.crypto.SecureNoteCategory
import io.openvault.app.core.crypto.TotpCode
import io.openvault.app.core.crypto.VaultItem
import io.openvault.app.core.media.IconLoader
import io.openvault.app.core.media.rememberWebsiteFavicon
import io.openvault.app.ui.theme.AppStrings
import io.openvault.app.ui.theme.LocalAccountAvatar
import io.openvault.app.ui.theme.LocalAccountDisplayName
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalAllowThirdPartyFavicons
import io.openvault.app.ui.theme.LocalShowWebsiteIcons
import io.openvault.app.ui.theme.LocalStrings
import io.openvault.app.ui.theme.OpenVaultMonoFontFamily
import kotlin.math.abs
import kotlin.math.roundToInt

enum class MainTab(
    @DrawableRes val activeIconRes: Int,
    @DrawableRes val idleIconRes: Int,
) {
    HOME(R.drawable.ic_nav_home_active, R.drawable.ic_nav_home_idle),
    VAULT_PLUS(R.drawable.ic_nav_vault_plus_active, R.drawable.ic_nav_vault_plus_idle),
    ITEMS(R.drawable.ic_nav_items_active, R.drawable.ic_nav_items_idle);

    fun label(s: AppStrings): String = when (this) {
        HOME -> s.tabHome
        VAULT_PLUS -> s.tabVaultPlus
        ITEMS -> s.tabItems
    }

    fun railLabel(s: AppStrings): String = when (this) {
        HOME -> s.tabHome
        VAULT_PLUS -> s.tabVaultPlus
        ITEMS -> s.tabItems
    }
}

@Composable
fun OpenVaultDotGridOverlay(
    modifier: Modifier = Modifier,
    fadeStartFraction: Float = 0.46f,
) {
    val c = LocalOpenVaultColors.current
    Canvas(modifier = modifier) {
        val stepPx = 15.dp.toPx()
        val radiusPx = 2.1.dp.toPx()
        val maxAlpha = if (c.isDark) 0.09f else 0.065f
        val fadeStartY = size.height * fadeStartFraction
        val fadeSpan = (size.height - fadeStartY).coerceAtLeast(1f)
        var y = 8.dp.toPx()
        while (y < size.height) {
            val progress = ((y - fadeStartY) / fadeSpan).coerceIn(0f, 1f)
            if (progress > 0f) {
                val dotColor = c.dotGridTint.copy(alpha = maxAlpha * progress)
                var x = 12.dp.toPx()
                while (x < size.width) {
                    drawCircle(
                        color = dotColor,
                        radius = radiusPx,
                        center = Offset(x, y),
                    )
                    x += stepPx
                }
            }
            y += stepPx
        }
    }
}

/**
 * Ambient backdrop matching the redesigned Dark (#000000 -> #041B35) and Light (#F3F5F8 -> #E4EEFC) canvases,
 * optionally overlaid with a subtle bottom-weighted dot grid texture.
 * Records only the background canvas into [LocalGlassBackdrop] (API 31+) so in-screen cards and buttons
 * can optically sample and refract it via [OnePassGlassSurface].
 */
@Composable
fun OpenVaultAmbientBackdrop(
    modifier: Modifier = Modifier,
    showDotGrid: Boolean = false,
    content: @Composable BoxScope.() -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val supportsBackdropCapture = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    val backdropLayer = rememberGraphicsLayer()
    val originInRoot = remember { mutableStateOf(Offset.Zero) }
    val backdropState = remember(backdropLayer) { GlassBackdropState(backdropLayer, originInRoot) }

    Box(
        modifier = modifier
            .fillMaxSize()
            .onGloballyPositioned { originInRoot.value = it.positionInRoot() },
    ) {
        Box(
            modifier = Modifier
                .matchParentSize()
                .then(
                    if (supportsBackdropCapture) {
                        Modifier.drawWithContent {
                            backdropLayer.record {
                                this@drawWithContent.drawContent()
                            }
                            drawLayer(backdropLayer)
                        }
                    } else {
                        Modifier
                    },
                )
                .background(
                    Brush.verticalGradient(
                        0.0f to c.ambientBgTop,
                        0.54f to c.ambientBgTop,
                        0.84f to c.ambientBgBottom,
                        1.0f to c.ambientBgBottom,
                    ),
                ),
        ) {
            if (showDotGrid) {
                OpenVaultDotGridOverlay(modifier = Modifier.fillMaxSize())
            }
        }

        CompositionLocalProvider(
            LocalGlassBackdrop provides if (supportsBackdropCapture) backdropState else null,
        ) {
            content()
        }
    }
}

/**
 * Crisp matte 1Password 8 Android card container.
 */
@Composable
fun OnePassCard(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 16.dp,
    backgroundColor: Color? = null,
    borderColor: Color? = null,
    padding: PaddingValues = PaddingValues(16.dp),
    onClick: (() -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val shape = RoundedCornerShape(cornerRadius)
    val bg = backgroundColor ?: c.surface
    val resolvedBorder = borderColor ?: if (c.isDark) Color.Transparent else c.cardBorder

    Surface(
        modifier = modifier
            .clip(shape)
            .let { if (onClick != null) it.clickable(onClick = onClick) else it },
        shape = shape,
        color = bg,
        border = if (resolvedBorder != Color.Transparent) BorderStroke(0.9.dp, resolvedBorder) else null,
    ) {
        Box(modifier = Modifier.padding(padding), content = content)
    }
}

/**
 * Authentic 1Password 8 Android Midnight-Navy Pill Search Bar.
 */
@Composable
fun OnePassSearchBar(
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String? = null,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val hint = placeholder ?: s.searchInVault
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(48.dp)
            .clip(CircleShape)
            .background(c.searchBackground)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(
            imageVector = Icons.Rounded.Search,
            contentDescription = null,
            tint = c.textPrimary.copy(alpha = 0.85f),
            modifier = Modifier.size(22.dp),
        )
        Box(modifier = Modifier.weight(1f)) {
            if (query.isEmpty()) {
                Text(
                    text = hint,
                    color = c.textSecondary,
                    fontSize = 16.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            BasicTextField(
                value = query,
                onValueChange = onQueryChange,
                singleLine = true,
                textStyle = TextStyle(
                    color = c.textPrimary,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Normal,
                ),
                cursorBrush = SolidColor(c.accent),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        if (query.isNotEmpty()) {
            Icon(
                imageVector = Icons.Rounded.Close,
                contentDescription = s.close,
                tint = c.textSecondary,
                modifier = Modifier
                    .size(20.dp)
                    .clickable { onQueryChange("") },
            )
        }
    }
}

/**
 * Single-Row Search Top Bar:
 * [ (🔍 Search...) ]  [Optional Action]  [Avatar -> Direct Accounts Screen]
 */
@Composable
fun OnePassTopSearchBar(
    email: String,
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String,
    onSearchActivated: (() -> Unit)? = null,
    onOpenAccounts: () -> Unit,
    leadingAction: (@Composable () -> Unit)? = null,
    trailingAction: (@Composable () -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val fold = LocalFoldableLayout.current

    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(
                horizontal = fold.horizontalPadding,
                vertical = if (fold.isNarrowCover) 8.dp else 10.dp,
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (fold.isNarrowCover) 4.dp else 8.dp),
    ) {
        if (leadingAction != null) {
            leadingAction()
        }

        if (onSearchActivated != null) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .height(48.dp)
                    .clip(CircleShape)
                    .background(c.searchBackground)
                    .clickable(onClick = onSearchActivated)
                    .padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Search,
                    contentDescription = null,
                    tint = c.textPrimary.copy(alpha = 0.85f),
                    modifier = Modifier.size(22.dp),
                )
                Text(
                    text = placeholder,
                    color = c.textSecondary,
                    fontSize = 16.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        } else {
            OnePassSearchBar(
                query = query,
                onQueryChange = onQueryChange,
                placeholder = placeholder,
                modifier = Modifier.weight(1f),
            )
        }

        if (trailingAction != null) {
            trailingAction()
        }

        OnePassAccountAvatar(
            email = email,
            onClick = onOpenAccounts,
            size = if (fold.isNarrowCover) 36.dp else 38.dp,
        )
    }
}

/**
 * Redesigned Home Top Bar (Frames 10 & 12):
 * [Search Icon]   [Xin Chào, / DisplayName]   [Circular Avatar -> Direct Settings · Accounts]
 */
@Composable
fun HomeGreetingTopBar(
    email: String,
    onSearchActivated: () -> Unit,
    onOpenAccounts: () -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    title: String? = null,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current

    val customDisplayName = LocalAccountDisplayName.current?.trim()?.takeIf { it.isNotEmpty() }
    val displayName = remember(email, customDisplayName) {
        if (customDisplayName != null) {
            customDisplayName
        } else {
            val local = email.substringBefore("@").trim()
            if (local.isNotBlank()) local.replaceFirstChar { it.uppercaseChar() } else "OpenVault"
        }
    }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(
                horizontal = fold.horizontalPadding,
                vertical = if (fold.isNarrowCover) 8.dp else 10.dp,
            ),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(
            onClick = onSearchActivated,
            modifier = Modifier.size(38.dp),
        ) {
            Icon(
                imageVector = Icons.Rounded.Search,
                contentDescription = s.searchInVault,
                tint = c.textPrimary,
                modifier = Modifier.size(20.dp),
            )
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                text = subtitle ?: s.greetingHello,
                color = c.textPrimary,
                fontSize = 13.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = title ?: displayName,
                color = c.textPrimary,
                fontSize = if (fold.isNarrowCover) 15.sp else 16.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }

        OnePassAccountAvatar(
            email = email,
            onClick = onOpenAccounts,
            size = if (fold.isNarrowCover) 36.dp else 38.dp,
        )
    }
}

/**
 * Tracks LazyListState scroll direction to collapse Extended FAB to '+' on scroll down
 * and expand it cleanly back to '+ New Item' when at top or scrolling up.
 */
@Composable
fun TrackFabScrollEffect(
    listState: LazyListState,
    onExpandedChange: (Boolean) -> Unit,
) {
    LaunchedEffect(listState) {
        var prevIndex = listState.firstVisibleItemIndex
        var prevOffset = listState.firstVisibleItemScrollOffset
        snapshotFlow { listState.firstVisibleItemIndex to listState.firstVisibleItemScrollOffset }
            .collect { (idx, off) ->
                if (idx == 0 && off <= 24) {
                    onExpandedChange(true)
                } else {
                    val delta = (idx - prevIndex) * 10_000 + (off - prevOffset)
                    if (delta > 16) {
                        onExpandedChange(false)
                    } else if (delta < -16) {
                        onExpandedChange(true)
                    }
                }
                prevIndex = idx
                prevOffset = off
            }
    }
}

/**
 * Signature 1Password 8 Android Cobalt-Blue Extended FAB ("+ New Item") that smoothly
 * collapses to a compact "+" square button while scrolling down.
 */
@Composable
fun OnePassExtendedFab(
    text: String? = null,
    expanded: Boolean = true,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val horizontalPad by animateDpAsState(
        targetValue = if (expanded) 20.dp else 15.dp,
        animationSpec = tween(220),
        label = "fab_pad",
    )
    Surface(
        onClick = onClick,
        modifier = modifier
            .height(54.dp)
            .defaultMinSize(minWidth = 54.dp),
        shape = RoundedCornerShape(16.dp),
        color = c.accentButtonBg,
        contentColor = c.accentButtonFg,
        shadowElevation = 6.dp,
    ) {
        Row(
            modifier = Modifier.padding(horizontal = horizontalPad),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            Icon(
                imageVector = Icons.Rounded.Add,
                contentDescription = text ?: s.newItem,
                modifier = Modifier.size(24.dp),
            )
            AnimatedVisibility(
                visible = expanded,
                enter = expandHorizontally(tween(220)) + fadeIn(tween(180)),
                exit = shrinkHorizontally(tween(180)) + fadeOut(tween(120)),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Spacer(modifier = Modifier.width(10.dp))
                    Text(
                        text = text ?: s.newItem,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}

/**
 * Figma `Shadow/Footer Blur` (`Frame 65`, Progressive Layer Blur Start: 0 -> End: 10):
 * progressively blurs scrolling content cleanly at the bottom edge behind [OpenVaultFloatingPillNavBar]
 * (real AGSL progressive blur on API 33+, masked BlurEffect on API 31–32, smooth vignette on API 28–30).
 */
@Composable
fun OpenVaultFooterBlurScrim(
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val fold = LocalFoldableLayout.current
    val density = LocalDensity.current
    val backdrop = LocalGlassContentBackdrop.current
    val navBottomDp = with(density) { WindowInsets.navigationBars.getBottom(this).toDp() }
    val totalHeight = (if (fold.isNarrowCover) 86.dp else 98.dp) + navBottomDp

    val rootTopLeftState = remember { mutableStateOf(Offset.Unspecified) }
    var boxSize by remember { mutableStateOf(IntSize.Zero) }
    val supportsAgsl = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
    val supportsLiveBlur = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    val progressiveEffect = rememberProgressiveBlurEffect(
        size = boxSize,
        startBlurDp = 0.dp,
        endBlurDp = 10.dp,
    )
    val fallbackBlurPx = with(density) { 10.dp.toPx() }

    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(totalHeight)
            .onSizeChanged { boxSize = it }
            .onGloballyPositioned { coords ->
                rootTopLeftState.value = coords.positionInRoot()
            },
    ) {
        when {
            supportsAgsl && progressiveEffect != null && backdrop != null -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .graphicsLayer {
                            clip = true
                            renderEffect = progressiveEffect
                        }
                        .drawWithContent {
                            val rootTopLeft = rootTopLeftState.value
                            val origin = backdrop.originInRoot.value
                            if (
                                rootTopLeft.isSpecified &&
                                origin.isSpecified &&
                                backdrop.layer.size.width > 0 &&
                                backdrop.layer.size.height > 0
                            ) {
                                translate(
                                    left = -(rootTopLeft.x - origin.x),
                                    top = -(rootTopLeft.y - origin.y),
                                ) {
                                    drawLayer(backdrop.layer)
                                }
                            }
                        },
                )
            }

            supportsLiveBlur && backdrop != null -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .graphicsLayer {
                            compositingStrategy = CompositingStrategy.Offscreen
                        }
                        .drawWithContent {
                            drawContent()
                            drawRect(
                                brush = Brush.verticalGradient(
                                    0.0f to Color.Transparent,
                                    1.0f to Color.Black,
                                ),
                                blendMode = BlendMode.DstIn,
                            )
                        },
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .graphicsLayer {
                                clip = true
                                renderEffect = BlurEffect(
                                    radiusX = fallbackBlurPx,
                                    radiusY = fallbackBlurPx,
                                    edgeTreatment = TileMode.Clamp,
                                )
                            }
                            .drawWithContent {
                                val rootTopLeft = rootTopLeftState.value
                                val origin = backdrop.originInRoot.value
                                if (
                                    rootTopLeft.isSpecified &&
                                    origin.isSpecified &&
                                    backdrop.layer.size.width > 0 &&
                                    backdrop.layer.size.height > 0
                                ) {
                                    translate(
                                        left = -(rootTopLeft.x - origin.x),
                                        top = -(rootTopLeft.y - origin.y),
                                    ) {
                                        drawLayer(backdrop.layer)
                                    }
                                }
                            },
                    )
                }
            }

            else -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(
                            Brush.verticalGradient(
                                0.0f to Color.Transparent,
                                1.0f to c.ambientBgBottom.copy(alpha = 0.72f),
                            ),
                        ),
                )
            }
        }
    }
}

enum class QuickMenuAction(@DrawableRes val iconRes: Int) {
    LOCK(R.drawable.ic_quick_lock),
    GENERATOR(R.drawable.ic_quick_key),
    QR_SCANNER(R.drawable.ic_quick_qr),
    SETTINGS(R.drawable.ic_quick_settings);

    fun contentDescription(s: AppStrings): String = when (this) {
        LOCK -> s.lockVault
        GENERATOR -> s.passwordGenerator
        QR_SCANNER -> s.scanQr2fa
        SETTINGS -> s.settings.removeSuffix("…")
    }
}

private fun quickActionOffsetDp(action: QuickMenuAction, isNarrowCover: Boolean): Pair<Dp, Dp> =
    if (isNarrowCover) {
        when (action) {
            QuickMenuAction.LOCK -> 20.dp to (-96).dp
            QuickMenuAction.GENERATOR -> (-43).dp to (-88).dp
            QuickMenuAction.QR_SCANNER -> (-88).dp to (-43).dp
            QuickMenuAction.SETTINGS -> (-96).dp to 20.dp
        }
    } else {
        when (action) {
            QuickMenuAction.LOCK -> 24.dp to (-116).dp
            QuickMenuAction.GENERATOR -> (-52).dp to (-106).dp
            QuickMenuAction.QR_SCANNER -> (-106).dp to (-52).dp
            QuickMenuAction.SETTINGS -> (-115).dp to 24.dp
        }
    }

private fun quickExpandedShiftDp(pillHeight: Dp, isNarrowCover: Boolean): Dp {
    val expandedSize = if (isNarrowCover) 86.dp else 103.dp
    return -(expandedSize - pillHeight) / 2f
}

/**
 * Floating Pill 3-tab Bottom Navigation Bar + detached circular '+' CTA button (Frames 10 & 12)
 * with finger-scrub sliding active pill, smooth Hold-0.5s charge ring + progressive haptics on '+',
 * and smooth left-pill collapse when [quickMenuOpen] reveals [AddItemsRadialMenuOverlay].
 */
@Composable
fun OpenVaultFloatingPillNavBar(
    selectedTab: MainTab,
    showAddButton: Boolean,
    addButtonOnLeft: Boolean = false,
    onSelect: (MainTab) -> Unit,
    onNewItem: () -> Unit,
    quickMenuOpen: Boolean = false,
    onQuickMenuOpenChange: (Boolean) -> Unit = {},
    hoveredQuickAction: QuickMenuAction? = null,
    onHoveredQuickActionChange: (QuickMenuAction?) -> Unit = {},
    onTriggerQuickAction: (QuickMenuAction) -> Unit = {},
    onAddButtonCenterPositioned: (Offset) -> Unit = {},
    backdrop: GlassBackdropState? = null,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    val haptic = LocalHapticFeedback.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val resolvedBackdrop = backdrop ?: LocalGlassContentBackdrop.current
    val tabs = MainTab.entries
    val pillHeight = if (fold.isNarrowCover) 58.dp else 66.dp

    val latestSelectedTab by rememberUpdatedState(selectedTab)
    val latestOnSelect by rememberUpdatedState(onSelect)
    val latestOnNewItem by rememberUpdatedState(onNewItem)
    val latestQuickMenuOpen by rememberUpdatedState(quickMenuOpen)
    val latestOnQuickMenuOpenChange by rememberUpdatedState(onQuickMenuOpenChange)
    val latestOnHoveredQuickActionChange by rememberUpdatedState(onHoveredQuickActionChange)
    val latestOnTriggerQuickAction by rememberUpdatedState(onTriggerQuickAction)

    var isDragging by remember { mutableStateOf(false) }
    var dragFingerX by remember { mutableFloatStateOf(0f) }
    var hoveredTab by remember(selectedTab) { mutableStateOf(selectedTab) }
    var innerWidthPx by remember { mutableFloatStateOf(0f) }
    val slotBounds = remember { mutableStateMapOf<MainTab, Pair<Float, Float>>() }

    var isHoldingAdd by remember { mutableStateOf(false) }
    val holdProgress = remember { Animatable(0f) }

    Box(
        modifier = modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = fold.horizontalPadding)
            .padding(bottom = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        BoxWithConstraints(
            modifier = Modifier
                .widthIn(max = 352.dp)
                .fillMaxWidth(),
        ) {
            val totalRowWidth = maxWidth
            val addGap = if (fold.isNarrowCover) 10.dp else 15.dp
            val normalPillWidth = if (showAddButton) {
                (totalRowWidth - addGap - pillHeight).coerceAtLeast(160.dp)
            } else {
                if (fold.isNarrowCover) 228.dp else 280.dp
            }
            val compactPillWidth = if (fold.isNarrowCover) 118.dp else 140.dp
            val animatedPillWidth by animateDpAsState(
                targetValue = if (quickMenuOpen && showAddButton) compactPillWidth else normalPillWidth,
                animationSpec = spring(dampingRatio = 0.78f, stiffness = Spring.StiffnessMediumLow),
                label = "nav_pill_collapse_w",
            )
            val activePillAlpha by animateFloatAsState(
                targetValue = if (quickMenuOpen) 0f else 1f,
                animationSpec = tween(160),
                label = "nav_active_pill_alpha",
            )

            val navPill: @Composable () -> Unit = {
                OnePassGlassSurface(
                    modifier = Modifier
                        .width(animatedPillWidth)
                        .height(pillHeight),
                    shape = CircleShape,
                    style = GlassStyle.PILL,
                    tintColor = c.floatingPillBg,
                    backdrop = resolvedBackdrop,
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(
                                horizontal = if (fold.isNarrowCover) 6.dp else 8.dp,
                                vertical = if (fold.isNarrowCover) 6.dp else 7.dp,
                            )
                            .onSizeChanged { innerWidthPx = it.width.toFloat() }
                            .pointerInput(Unit) {
                                detectHorizontalDragGestures(
                                    onDragStart = { offset ->
                                        if (latestQuickMenuOpen) return@detectHorizontalDragGestures
                                        isDragging = true
                                        dragFingerX = offset.x
                                        if (innerWidthPx > 0f) {
                                            val idx = ((offset.x / innerWidthPx) * tabs.size)
                                                .toInt()
                                                .coerceIn(0, tabs.lastIndex)
                                            val next = tabs[idx]
                                            if (next != hoveredTab) {
                                                hoveredTab = next
                                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                            }
                                        }
                                    },
                                    onHorizontalDrag = { change, _ ->
                                        if (!isDragging || latestQuickMenuOpen) return@detectHorizontalDragGestures
                                        change.consume()
                                        dragFingerX = change.position.x
                                        if (innerWidthPx > 0f) {
                                            val idx = ((change.position.x / innerWidthPx) * tabs.size)
                                                .toInt()
                                                .coerceIn(0, tabs.lastIndex)
                                            val next = tabs[idx]
                                            if (next != hoveredTab) {
                                                hoveredTab = next
                                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                            }
                                        }
                                    },
                                    onDragEnd = {
                                        if (!isDragging) return@detectHorizontalDragGestures
                                        isDragging = false
                                        val committed = hoveredTab
                                        if (committed != latestSelectedTab) {
                                            latestOnSelect(committed)
                                        }
                                    },
                                    onDragCancel = {
                                        isDragging = false
                                        hoveredTab = latestSelectedTab
                                    },
                                )
                            },
                    ) {
                        val activeTab = if (isDragging) hoveredTab else selectedTab
                        val resting = slotBounds[activeTab]
                        if (resting != null && innerWidthPx > 0f && activePillAlpha > 0.01f) {
                            val targetWidth = resting.second
                            val targetLeft = if (isDragging) {
                                (dragFingerX - targetWidth / 2f).coerceIn(
                                    0f,
                                    (innerWidthPx - targetWidth).coerceAtLeast(0f),
                                )
                            } else {
                                resting.first
                            }
                            val pillLeft by animateFloatAsState(
                                targetValue = targetLeft,
                                animationSpec = if (isDragging) {
                                    spring(dampingRatio = 0.88f, stiffness = Spring.StiffnessHigh)
                                } else {
                                    spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMediumLow)
                                },
                                label = "fp_pill_left",
                            )
                            val pillWidth by animateFloatAsState(
                                targetValue = targetWidth,
                                animationSpec = spring(
                                    dampingRatio = 0.78f,
                                    stiffness = Spring.StiffnessMediumLow,
                                ),
                                label = "fp_pill_width",
                            )
                            val dragScaleX by animateFloatAsState(
                                targetValue = if (isDragging) 1.04f else 1f,
                                animationSpec = spring(dampingRatio = 0.65f, stiffness = Spring.StiffnessMedium),
                                label = "fp_drag_sx",
                            )
                            val dragScaleY by animateFloatAsState(
                                targetValue = if (isDragging) 0.96f else 1f,
                                animationSpec = spring(dampingRatio = 0.65f, stiffness = Spring.StiffnessMedium),
                                label = "fp_drag_sy",
                            )
                            OnePassGlassSurface(
                                modifier = Modifier
                                    .offset { IntOffset(pillLeft.roundToInt(), 0) }
                                    .width(with(density) { pillWidth.toDp() })
                                    .fillMaxHeight()
                                    .graphicsLayer {
                                        scaleX = dragScaleX
                                        scaleY = dragScaleY
                                        alpha = activePillAlpha
                                    },
                                shape = CircleShape,
                                style = GlassStyle.PILL,
                                tintColor = c.floatingPillActive,
                                backdrop = resolvedBackdrop,
                            ) { }
                        }

                        Row(
                            modifier = Modifier.fillMaxSize(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            tabs.forEach { tab ->
                                val active = !quickMenuOpen && (tab == activeTab)
                                val label = tab.label(s)
                                val contentTint by animateColorAsState(
                                    targetValue = if (active) c.floatingPillActiveFg else c.navInactiveContent,
                                    animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                                    label = "fp_tint",
                                )
                                val iconScale by animateFloatAsState(
                                    targetValue = if (active) 1.08f else 0.94f,
                                    animationSpec = spring(
                                        dampingRatio = 0.52f,
                                        stiffness = Spring.StiffnessMedium,
                                    ),
                                    label = "fp_scale",
                                )
                                Row(
                                    modifier = Modifier
                                        .then(
                                            if (active) Modifier.wrapContentWidth() else Modifier.weight(1f),
                                        )
                                        .fillMaxHeight()
                                        .onGloballyPositioned { coords ->
                                            if (!quickMenuOpen) {
                                                slotBounds[tab] = coords.positionInParent().x to coords.size.width.toFloat()
                                            }
                                        }
                                        .clip(CircleShape)
                                        .clickable(
                                            enabled = !quickMenuOpen,
                                            interactionSource = remember { MutableInteractionSource() },
                                            indication = null,
                                        ) {
                                            if (tab != selectedTab) {
                                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                onSelect(tab)
                                            }
                                        }
                                        .animateContentSize(
                                            animationSpec = spring(
                                                dampingRatio = 0.74f,
                                                stiffness = Spring.StiffnessMediumLow,
                                            ),
                                        )
                                        .then(
                                            if (active) {
                                                Modifier.padding(horizontal = if (fold.isNarrowCover) 14.dp else 18.dp)
                                            } else {
                                                Modifier
                                            },
                                        ),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.Center,
                                ) {
                                    Icon(
                                        painter = painterResource(if (active) tab.activeIconRes else tab.idleIconRes),
                                        contentDescription = label,
                                        tint = contentTint,
                                        modifier = Modifier
                                            .size(
                                                if (active) {
                                                    if (fold.isNarrowCover) 24.dp else 30.dp
                                                } else {
                                                    20.dp
                                                },
                                            )
                                            .graphicsLayer {
                                                scaleX = iconScale
                                                scaleY = iconScale
                                            },
                                    )
                                    AnimatedVisibility(
                                        visible = active,
                                        enter = expandHorizontally(
                                            animationSpec = spring(
                                                dampingRatio = 0.75f,
                                                stiffness = Spring.StiffnessMediumLow,
                                            ),
                                        ) + fadeIn(tween(180)),
                                        exit = shrinkHorizontally(
                                            animationSpec = spring(
                                                dampingRatio = 0.85f,
                                                stiffness = Spring.StiffnessMedium,
                                            ),
                                        ) + fadeOut(tween(110)),
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Spacer(modifier = Modifier.width(if (fold.isNarrowCover) 6.dp else 8.dp))
                                            Text(
                                                text = label,
                                                color = c.floatingPillActiveFg,
                                                fontSize = if (fold.isNarrowCover) 14.sp else 17.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                maxLines = 1,
                                                softWrap = false,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            val addButton: @Composable () -> Unit = {
                val holdScale by animateFloatAsState(
                    targetValue = when {
                        isHoldingAdd -> 0.92f
                        else -> 1f
                    },
                    animationSpec = spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessMedium),
                    label = "add_hold_bounce",
                )
                val chargeRingColor = c.accent
                val chargeHaloColor = c.floatingPillActive.copy(alpha = 0.35f)
                val hitRadiusPx = with(density) { (if (fold.isNarrowCover) 44.dp else 52.dp).toPx() }
                val shiftPx = with(density) { quickExpandedShiftDp(pillHeight, fold.isNarrowCover).toPx() }
                val xSign = if (addButtonOnLeft) -1f else 1f
                val actionCentersPx = remember(fold.isNarrowCover, density, addButtonOnLeft) {
                    QuickMenuAction.entries.associateWith { action ->
                        val (dx, dy) = quickActionOffsetDp(action, fold.isNarrowCover)
                        with(density) { Offset((shiftPx + dx.toPx()) * xSign, shiftPx + dy.toPx()) }
                    }
                }

                Box(
                    modifier = Modifier
                        .size(pillHeight)
                        .onGloballyPositioned { coords ->
                            onAddButtonCenterPositioned(coords.boundsInRoot().center)
                        }
                        .pointerInput(fold.isNarrowCover, pillHeight, addButtonOnLeft) {
                                awaitEachGesture {
                                    awaitFirstDown(requireUnconsumed = false)
                                    if (latestQuickMenuOpen) {
                                        var released = false
                                        while (!released) {
                                            val event = awaitPointerEvent()
                                            val change = event.changes.firstOrNull() ?: break
                                            if (!change.pressed) {
                                                released = true
                                                latestOnQuickMenuOpenChange(false)
                                            }
                                        }
                                        return@awaitEachGesture
                                    }

                                    var activated = false
                                    var currentHovered: QuickMenuAction? = null
                                    var holdJob: Job? = null
                                    isHoldingAdd = true

                                    holdJob = scope.launch {
                                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        holdProgress.snapTo(0f)
                                        holdProgress.animateTo(
                                            targetValue = 0.5f,
                                            animationSpec = tween(durationMillis = 250, easing = LinearEasing),
                                        )
                                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        holdProgress.animateTo(
                                            targetValue = 1f,
                                            animationSpec = tween(durationMillis = 250, easing = LinearEasing),
                                        )
                                        activated = true
                                        isHoldingAdd = false
                                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                                        latestOnQuickMenuOpenChange(true)
                                    }

                                    val btnCenter = Offset(size.width / 2f, size.height / 2f)
                                    while (true) {
                                        val event = awaitPointerEvent()
                                        val change = event.changes.firstOrNull() ?: break
                                        val deltaFromCenter = change.position - btnCenter

                                        if (!activated) {
                                            if (!change.pressed) {
                                                holdJob.cancel()
                                                isHoldingAdd = false
                                                scope.launch { holdProgress.animateTo(0f, tween(140)) }
                                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                latestOnNewItem()
                                                break
                                            } else if (deltaFromCenter.getDistance() > size.width * 0.90f) {
                                                holdJob.cancel()
                                                isHoldingAdd = false
                                                scope.launch { holdProgress.animateTo(0f, tween(140)) }
                                                break
                                            }
                                        } else {
                                            change.consume()
                                            val nearest = actionCentersPx
                                                .mapValues { (_, pt) -> (deltaFromCenter - pt).getDistance() }
                                                .filterValues { it <= hitRadiusPx }
                                                .minByOrNull { it.value }
                                                ?.key
                                            if (nearest != currentHovered) {
                                                currentHovered = nearest
                                                latestOnHoveredQuickActionChange(nearest)
                                                if (nearest != null) {
                                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                }
                                            }
                                            if (!change.pressed) {
                                                isHoldingAdd = false
                                                scope.launch { holdProgress.snapTo(0f) }
                                                val chosen = currentHovered
                                                latestOnHoveredQuickActionChange(null)
                                                if (chosen != null) {
                                                    haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                                                    latestOnTriggerQuickAction(chosen)
                                                }
                                                break
                                            }
                                        }
                                    }
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        val pulseFraction = holdProgress.value
                        val buttonAlpha = if (quickMenuOpen) 0f else 1f
                        if (pulseFraction > 0.01f && !quickMenuOpen) {
                            Canvas(
                                modifier = Modifier
                                    .size(pillHeight + 12.dp),
                            ) {
                                val strokePx = 3.5.dp.toPx()
                                val inset = strokePx / 2f
                                val arcRectSize = Size(size.width - strokePx, size.height - strokePx)
                                drawCircle(
                                    color = chargeHaloColor,
                                    radius = size.minDimension / 2f,
                                    style = Stroke(width = 2.dp.toPx()),
                                )
                                drawArc(
                                    color = chargeRingColor,
                                    startAngle = -90f,
                                    sweepAngle = 360f * pulseFraction,
                                    useCenter = false,
                                    topLeft = Offset(inset, inset),
                                    size = arcRectSize,
                                    style = Stroke(width = strokePx, cap = StrokeCap.Round),
                                )
                            }
                        }

                        OnePassGlassSurface(
                            modifier = Modifier
                                .size(pillHeight)
                                .graphicsLayer {
                                    scaleX = holdScale
                                    scaleY = holdScale
                                    alpha = buttonAlpha
                                },
                            shape = CircleShape,
                            style = GlassStyle.PILL,
                            tintColor = c.floatingPillBg,
                            backdrop = resolvedBackdrop,
                        ) {
                            Box(
                                modifier = Modifier.fillMaxSize(),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Add,
                                    contentDescription = s.newItem,
                                    tint = c.floatingAddFg,
                                    modifier = Modifier
                                        .size(if (fold.isNarrowCover) 26.dp else 30.dp)
                                        .graphicsLayer {
                                            rotationZ = pulseFraction * 20f
                                        },
                                )
                            }
                        }
                    }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = if (showAddButton) Arrangement.SpaceBetween else Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (showAddButton && addButtonOnLeft) {
                    addButton()
                    navPill()
                } else {
                    navPill()
                    if (showAddButton) {
                        addButton()
                    }
                }
            }
        }
    }
}

/**
 * Full-screen Radial Speed-Dial Menu Overlay shown after holding the '+' button for 0.5 seconds (Frame 12).
 * Supports both drag-and-release during the hold gesture and tap-after-release, illuminates on hover/press/activation,
 * and reverses smoothly back to the resting Nav Bar on '×', outside dim scrim tap, or system Back.
 */
@Composable
fun AddItemsRadialMenuOverlay(
    visible: Boolean,
    anchorCenterInRoot: Offset,
    hoveredAction: QuickMenuAction?,
    activatedAction: QuickMenuAction? = null,
    onSelectAction: (QuickMenuAction) -> Unit,
    onDismiss: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    val haptic = LocalHapticFeedback.current
    val density = LocalDensity.current

    var keepMounted by remember { mutableStateOf(visible) }
    if (visible) keepMounted = true
    val openProgress = remember { Animatable(0f) }
    val burstProgress = remember { Animatable(0f) }

    LaunchedEffect(visible) {
        if (visible) {
            openProgress.animateTo(
                targetValue = 1f,
                animationSpec = spring(dampingRatio = 0.64f, stiffness = Spring.StiffnessMediumLow),
            )
        } else {
            openProgress.animateTo(
                targetValue = 0f,
                animationSpec = spring(dampingRatio = 0.88f, stiffness = Spring.StiffnessMedium),
            )
            keepMounted = false
        }
    }

    LaunchedEffect(activatedAction) {
        if (activatedAction != null) {
            burstProgress.snapTo(0f)
            burstProgress.animateTo(1f, animationSpec = tween(durationMillis = 200))
        } else {
            burstProgress.snapTo(0f)
        }
    }

    if (!keepMounted || anchorCenterInRoot == Offset.Zero) return

    var overlayTopLeft by remember { mutableStateOf(Offset.Zero) }
    var overlayWidthPx by remember { mutableFloatStateOf(0f) }

    val pillHeight = if (fold.isNarrowCover) 58.dp else 66.dp
    val expandedSize = if (fold.isNarrowCover) 86.dp else 103.dp
    val actionSize = if (fold.isNarrowCover) 55.dp else 64.dp
    val shiftPx = with(density) { quickExpandedShiftDp(pillHeight, fold.isNarrowCover).toPx() }
    val p = openProgress.value
    val scrimAlpha = (if (c.isDark) 0.85f else 0.55f) * p.coerceIn(0f, 1f)

    val localAnchor = anchorCenterInRoot - overlayTopLeft
    val isAnchorOnLeft = overlayWidthPx > 0f && localAnchor.x < overlayWidthPx * 0.5f
    val xSign = if (isAnchorOnLeft) -1f else 1f
    val expandedCenter = localAnchor + Offset(shiftPx * xSign, shiftPx)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .onGloballyPositioned { coords ->
                overlayTopLeft = coords.positionInRoot()
                overlayWidthPx = coords.size.width.toFloat()
            }
            .background(Color.Black.copy(alpha = scrimAlpha))
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = {
                    if (visible && activatedAction == null) {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onDismiss()
                    }
                },
            ),
    ) {
        // 4 Radial Quick Action Buttons fanning along the quarter arc
        QuickMenuAction.entries.forEachIndexed { idx, action ->
            val delayStart = idx * 0.06f
            val itemProg = ((p - delayStart) / (1f - delayStart)).coerceIn(0f, 1.08f)
            val interactionSource = remember { MutableInteractionSource() }
            val isPressed by interactionSource.collectIsPressedAsState()
            val isHovered = hoveredAction == action
            val isActivated = activatedAction == action
            val isLit = isHovered || isPressed || isActivated
            val otherActivated = activatedAction != null && !isActivated
            val hoverScale by animateFloatAsState(
                targetValue = when {
                    isActivated -> 1.24f
                    isLit -> 1.16f
                    else -> 1f
                },
                animationSpec = spring(dampingRatio = 0.50f, stiffness = Spring.StiffnessMedium),
                label = "quick_hover_$idx",
            )
            val dimFactor by animateFloatAsState(
                targetValue = if (otherActivated) 0.42f else 1f,
                animationSpec = tween(100),
                label = "quick_dim_$idx",
            )
            val (dxDp, dyDp) = quickActionOffsetDp(action, fold.isNarrowCover)
            val targetCenter = expandedCenter + with(density) {
                Offset(dxDp.toPx() * xSign, dyDp.toPx())
            }
            val currentCenter = lerp(localAnchor, targetCenter, itemProg)
            val actionHalfPx = with(density) { (actionSize / 2f).toPx() }
            val glowCanvasSize = actionSize + 44.dp
            val glowHalfPx = with(density) { (glowCanvasSize / 2f).toPx() }
            val actionBg by animateColorAsState(
                targetValue = if (isLit) c.floatingPillActive else c.midnightSheet,
                animationSpec = tween(90),
                label = "quick_bg_$idx",
            )
            val actionBorder by animateColorAsState(
                targetValue = when {
                    isActivated -> c.floatingPillActiveFg
                    isLit -> c.floatingPillActiveFg.copy(alpha = 0.75f)
                    else -> c.midnightBorder
                },
                animationSpec = tween(90),
                label = "quick_border_$idx",
            )
            val iconTint by animateColorAsState(
                targetValue = if (isLit) c.floatingPillActiveFg else c.textSecondary,
                animationSpec = tween(90),
                label = "quick_tint_$idx",
            )

            if (isLit) {
                val haloPrimary = c.floatingPillActive.copy(alpha = if (isActivated) 0.72f else 0.45f)
                val haloSecondary = c.accent.copy(alpha = if (isActivated) 0.34f else 0.18f)
                val ringColor = c.floatingPillActiveFg
                val burst = burstProgress.value
                Canvas(
                    modifier = Modifier
                        .offset {
                            IntOffset(
                                (currentCenter.x - glowHalfPx).roundToInt(),
                                (currentCenter.y - glowHalfPx).roundToInt(),
                            )
                        }
                        .size(glowCanvasSize)
                        .graphicsLayer {
                            alpha = itemProg.coerceIn(0f, 1f)
                        },
                ) {
                    val glowRadius = size.minDimension / 2f
                    drawCircle(
                        brush = Brush.radialGradient(
                            colorStops = arrayOf(
                                0.0f to haloPrimary,
                                0.55f to haloSecondary,
                                1.0f to Color.Transparent,
                            ),
                            center = center,
                            radius = glowRadius,
                        ),
                        radius = glowRadius,
                        center = center,
                    )
                    if (isActivated) {
                        val ringAlpha = (1f - burst).coerceIn(0f, 1f) * 0.85f
                        val ringRadius = actionHalfPx * (0.95f + 0.67f * burst)
                        drawCircle(
                            color = ringColor.copy(alpha = ringAlpha),
                            radius = ringRadius,
                            center = center,
                            style = Stroke(width = 2.5.dp.toPx()),
                        )
                    }
                }
            }

            Surface(
                onClick = {
                    if (visible && activatedAction == null) {
                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                        onSelectAction(action)
                    }
                },
                interactionSource = interactionSource,
                shape = CircleShape,
                color = actionBg,
                border = BorderStroke(
                    width = when {
                        isActivated -> 2.dp
                        isLit -> 1.5.dp
                        else -> 0.9.dp
                    },
                    color = actionBorder,
                ),
                shadowElevation = when {
                    isActivated -> 18.dp
                    isLit -> 14.dp
                    else -> 4.dp
                },
                modifier = Modifier
                    .offset {
                        IntOffset(
                            (currentCenter.x - actionHalfPx).roundToInt(),
                            (currentCenter.y - actionHalfPx).roundToInt(),
                        )
                    }
                    .size(actionSize)
                    .graphicsLayer {
                        val sFactor = itemProg.coerceAtLeast(0f) * hoverScale
                        scaleX = sFactor
                        scaleY = sFactor
                        alpha = itemProg.coerceIn(0f, 1f) * dimFactor
                    },
            ) {
                Box(contentAlignment = Alignment.Center) {
                    val iconDp = when {
                        action == QuickMenuAction.GENERATOR && fold.isNarrowCover -> 27.dp
                        action == QuickMenuAction.GENERATOR -> 31.dp
                        fold.isNarrowCover -> 25.dp
                        else -> 29.dp
                    }
                    Icon(
                        painter = painterResource(action.iconRes),
                        contentDescription = action.contentDescription(s),
                        tint = iconTint,
                        modifier = Modifier.size(iconDp),
                    )
                }
            }
        }

        // Expanded '+' morphed into '×' button anchored over the bottom-right CTA position
        val currentBtnSize = lerp(pillHeight, expandedSize, p.coerceIn(0f, 1.06f))
        val currentBtnCenter = lerp(localAnchor, expandedCenter, p)
        val btnHalfPx = with(density) { (currentBtnSize / 2f).toPx() }
        val currentIconSize = lerp(
            if (fold.isNarrowCover) 24.dp else 28.dp,
            if (fold.isNarrowCover) 36.dp else 44.dp,
            p.coerceIn(0f, 1f),
        )

        Surface(
            onClick = {
                if (visible && activatedAction == null) {
                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    onDismiss()
                }
            },
            shape = CircleShape,
            color = c.floatingPillActive,
            contentColor = c.floatingPillActiveFg,
            shadowElevation = 14.dp,
            modifier = Modifier
                .offset {
                    IntOffset(
                        (currentBtnCenter.x - btnHalfPx).roundToInt(),
                        (currentBtnCenter.y - btnHalfPx).roundToInt(),
                    )
                }
                .size(currentBtnSize),
        ) {
            Box(contentAlignment = Alignment.Center) {
                Icon(
                    imageVector = Icons.Rounded.Add,
                    contentDescription = s.close,
                    tint = c.floatingPillActiveFg,
                    modifier = Modifier
                        .size(currentIconSize)
                        .graphicsLayer {
                            rotationZ = 45f * p
                        },
                )
            }
        }
    }
}

/**
 * Legacy 1Password-style Bottom Navigation Bar (retained as fallback if needed).
 */
@Composable
fun OnePassBottomBar(
    selectedTab: MainTab,
    onSelect: (MainTab) -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    Column(
        modifier = modifier
            .fillMaxWidth()
            .background(c.navBarBg)
            .navigationBarsPadding(),
    ) {
        if (!c.isDark) {
            HorizontalDivider(color = c.divider, thickness = 0.7.dp)
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = if (fold.isNarrowCover) 4.dp else 10.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            MainTab.entries.forEach { tab ->
                val active = tab == selectedTab
                val label = tab.label(s)
                val tint by animateColorAsState(
                    targetValue = if (active) c.navActiveContent else c.navInactiveContent,
                    animationSpec = tween(150),
                    label = "nav_tint",
                )
                val pillBg by animateColorAsState(
                    targetValue = if (active) c.navActivePill else Color.Transparent,
                    animationSpec = tween(150),
                    label = "nav_pill",
                )

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(14.dp))
                        .clickable { onSelect(tab) }
                        .padding(vertical = 2.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .width(if (fold.isNarrowCover) 44.dp else 56.dp)
                            .height(34.dp)
                            .clip(CircleShape)
                            .background(pillBg),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            painter = painterResource(if (active) tab.activeIconRes else tab.idleIconRes),
                            contentDescription = label,
                            tint = tint,
                            modifier = Modifier.size(if (fold.isNarrowCover) 21.dp else 23.dp),
                        )
                    }
                    Text(
                        text = label,
                        color = tint,
                        fontSize = if (fold.isNarrowCover) 10.5.sp else 11.5.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

/**
 * Dedicated Search Mode View (Frame 15):
 * - Ambient gradient + Dot Grid backdrop
 * - Clean top bar with <- Back + live input + accent underline + clear button
 * - Centered magnifying-glass empty state when query is blank
 * - Result count caption + individual midnight rounded result cards as user types
 */
@Composable
fun OnePassSearchModeView(
    email: String,
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String,
    results: List<VaultItem>,
    selectedItemId: String? = null,
    autoFocus: Boolean = true,
    onSelectItem: (VaultItem) -> Unit,
    onCloseSearch: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenGenerator: () -> Unit,
    onOpenQrScanner: () -> Unit,
    onSync: () -> Unit,
    onLock: () -> Unit,
    isSyncing: Boolean = false,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    val focusRequester = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current

    BackHandler(enabled = autoFocus, onBack = onCloseSearch)

    LaunchedEffect(autoFocus) {
        if (autoFocus) {
            runCatching { focusRequester.requestFocus() }
        } else {
            runCatching {
                focusManager.clearFocus()
                keyboardController?.hide()
            }
        }
    }

    OpenVaultAmbientBackdrop(showDotGrid = true) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding(),
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 8.dp, end = 12.dp, top = 10.dp, bottom = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    IconButton(onClick = onCloseSearch) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                            contentDescription = s.back,
                            tint = c.textPrimary,
                        )
                    }

                    Box(modifier = Modifier.weight(1f)) {
                        if (query.isEmpty()) {
                            Text(
                                text = placeholder,
                                color = c.textSecondary,
                                fontSize = 16.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        BasicTextField(
                            value = query,
                            onValueChange = onQueryChange,
                            singleLine = true,
                            textStyle = TextStyle(
                                color = c.textPrimary,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Normal,
                            ),
                            cursorBrush = SolidColor(c.accent),
                            modifier = Modifier
                                .fillMaxWidth()
                                .focusRequester(focusRequester),
                        )
                    }

                    if (query.isNotEmpty()) {
                        IconButton(onClick = { onQueryChange("") }, modifier = Modifier.size(36.dp)) {
                            Icon(Icons.Rounded.Close, contentDescription = s.close, tint = c.textSecondary, modifier = Modifier.size(20.dp))
                        }
                    }
                }
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(2.dp)
                        .background(c.accent),
                )
            }

            if (query.isBlank()) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(horizontal = 32.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Canvas(modifier = Modifier.size(86.dp)) {
                            val ringRadius = size.minDimension * 0.30f
                            val ringCenter = Offset(size.width * 0.42f, size.height * 0.40f)
                            drawCircle(
                                color = if (c.isDark) Color(0xFF1A2234) else Color(0xFFE5E7EB),
                                radius = ringRadius,
                                center = ringCenter,
                            )
                            drawCircle(
                                color = if (c.isDark) Color(0xFF4B5568) else Color(0xFF9CA3AF),
                                radius = ringRadius,
                                center = ringCenter,
                                style = Stroke(width = 6.dp.toPx()),
                            )
                            drawArc(
                                color = if (c.isDark) Color(0xFF343C4E) else Color(0xFFF3F4F6),
                                startAngle = 205f,
                                sweepAngle = 70f,
                                useCenter = false,
                                topLeft = Offset(ringCenter.x - ringRadius * 0.65f, ringCenter.y - ringRadius * 0.65f),
                                size = Size(ringRadius * 1.3f, ringRadius * 1.3f),
                                style = Stroke(width = 3.dp.toPx(), cap = StrokeCap.Round),
                            )
                            drawLine(
                                color = if (c.isDark) Color(0xFF4B5568) else Color(0xFF9CA3AF),
                                start = Offset(ringCenter.x + ringRadius * 0.72f, ringCenter.y + ringRadius * 0.72f),
                                end = Offset(size.width * 0.84f, size.height * 0.84f),
                                strokeWidth = 9.dp.toPx(),
                                cap = StrokeCap.Round,
                            )
                        }
                        Text(
                            text = if (s.isVi) "Tìm Kiếm" else "Search",
                            color = c.textPrimary.copy(alpha = 0.88f),
                            fontSize = 24.sp,
                            fontWeight = FontWeight.Bold,
                        )
                        Text(
                            text = if (s.isVi) "Tìm Theo Tên Tài Khoản, Email, Trang Web Hoặc Thư Mục." else "Search For An Item, Category, Or Folder.",
                            color = c.textSecondary,
                            fontSize = 15.5.sp,
                            lineHeight = 22.sp,
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        )
                    }
                }
            } else {
                Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.TopCenter,
                ) {
                    LazyColumn(
                        modifier = Modifier
                            .widthIn(max = 680.dp)
                            .fillMaxSize(),
                        contentPadding = PaddingValues(
                            start = fold.horizontalPadding,
                            end = fold.horizontalPadding,
                            top = 14.dp,
                            bottom = 48.dp,
                        ),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        item {
                            Text(
                                text = if (results.isEmpty()) {
                                    "${s.noMatchingItems} \"$query\""
                                } else {
                                    "${results.size} ${s.matchingResultsSuffix}"
                                },
                                color = c.textSecondary,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                modifier = Modifier.padding(bottom = 2.dp),
                            )
                        }
                        items(results.size, key = { results[it].id }) { idx ->
                            val item = results[idx]
                            OnePassCard(
                                modifier = Modifier.fillMaxWidth(),
                                cornerRadius = 12.dp,
                                backgroundColor = c.midnightCard,
                                borderColor = if (fold.isTwoPane && item.id == selectedItemId) c.accent else c.midnightBorder,
                                padding = PaddingValues(vertical = 2.dp),
                            ) {
                                OnePassItemRow(
                                    item = item,
                                    showFavoriteBadge = true,
                                    selected = fold.isTwoPane && item.id == selectedItemId,
                                    onClick = { onSelectItem(item) },
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * Refined Slim Navigation Rail for Unfolded Galaxy Z Fold 3 / Tablets (Requirement #18 — Image 29 polish):
 * Clean minimal vertical rail with top OpenVault crest, centered 3 pill destinations, and sleek bottom Cobalt '+'.
 */
@Composable
fun OnePassNavigationRail(
    selectedTab: MainTab,
    onSelect: (MainTab) -> Unit,
    onNewItem: () -> Unit,
    onQuickMenuOpen: () -> Unit = {},
    onAddButtonCenterPositioned: (Offset) -> Unit = {},
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val railHoldProgress = remember { Animatable(0f) }
    Row(modifier = modifier.fillMaxHeight()) {
        Column(
            modifier = Modifier
                .width(72.dp)
                .fillMaxHeight()
                .background(if (c.isDark) Color(0xFF0E0F12) else c.navBarBg)
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(vertical = 16.dp, horizontal = 6.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            OpenVaultBrandCrest(size = 34.dp)

            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                MainTab.entries.forEach { tab ->
                    val active = tab == selectedTab
                    val tint by animateColorAsState(
                        targetValue = if (active) c.navActiveContent else c.navInactiveContent,
                        animationSpec = tween(150),
                        label = "rail_tint",
                    )
                    val pillBg by animateColorAsState(
                        targetValue = if (active) c.navActivePill else Color.Transparent,
                        animationSpec = tween(150),
                        label = "rail_pill",
                    )

                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .clickable { onSelect(tab) }
                            .padding(vertical = 4.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .width(52.dp)
                                .height(32.dp)
                                .clip(CircleShape)
                                .background(pillBg),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                painter = painterResource(if (active) tab.activeIconRes else tab.idleIconRes),
                                contentDescription = tab.label(s),
                                tint = tint,
                                modifier = Modifier.size(21.dp),
                            )
                        }
                        Text(
                            text = tab.railLabel(s),
                            color = tint,
                            fontSize = 11.sp,
                            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            val latestRailNewItem by rememberUpdatedState(onNewItem)
            val latestRailQuickMenu by rememberUpdatedState(onQuickMenuOpen)
            Box(
                modifier = Modifier
                    .size(46.dp)
                    .onGloballyPositioned { coords ->
                        onAddButtonCenterPositioned(coords.boundsInRoot().center)
                    }
                    .pointerInput(Unit) {
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false)
                            var triggered = false
                            val holdJob = scope.launch {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                railHoldProgress.snapTo(0f)
                                railHoldProgress.animateTo(0.5f, tween(250, easing = LinearEasing))
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                railHoldProgress.animateTo(1f, tween(250, easing = LinearEasing))
                                triggered = true
                                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                                latestRailQuickMenu()
                            }
                            while (true) {
                                val ev = awaitPointerEvent()
                                val ch = ev.changes.firstOrNull() ?: break
                                if (!ch.pressed) {
                                    holdJob.cancel()
                                    scope.launch { railHoldProgress.snapTo(0f) }
                                    if (!triggered) latestRailNewItem()
                                    break
                                }
                            }
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Surface(
                    modifier = Modifier.size(46.dp),
                    shape = RoundedCornerShape(14.dp),
                    color = c.accentButtonBg,
                    contentColor = c.accentButtonFg,
                    shadowElevation = 4.dp,
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(Icons.Rounded.Add, contentDescription = s.newItem, modifier = Modifier.size(23.dp))
                    }
                }
            }
        }

        Box(
            modifier = Modifier
                .width(0.8.dp)
                .fillMaxHeight()
                .background(c.divider),
        )
    }
}

/**
 * Circular Account Avatar — automatically shows custom user photo when set!
 */
@Composable
fun OnePassAccountAvatar(
    email: String,
    onClick: (() -> Unit)? = null,
    size: Dp = 36.dp,
    avatarBase64Override: String? = null,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val avatarB64 = avatarBase64Override ?: LocalAccountAvatar.current
    val bitmap = remember(avatarB64) { IconLoader.decodeBase64Bitmap(avatarB64) }
    val initial = email.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "O"
    val shape = CircleShape

    Box(
        modifier = modifier
            .size(size)
            .clip(shape)
            .background(c.accentSoft)
            .let { if (onClick != null) it.clickable(onClick = onClick) else it },
        contentAlignment = Alignment.Center,
    ) {
        if (bitmap != null) {
            Image(
                bitmap = bitmap,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            Text(
                text = initial,
                color = c.accent,
                fontSize = (size.value * 0.44f).sp,
                fontWeight = FontWeight.Bold,
            )
        }
    }
}

/**
 * Signature 1Password 8 Android Purple Diagonal-Striped "Editing" Header.
 */
@Composable
fun EditingStripedHeader(
    title: String,
    saveEnabled: Boolean,
    isSaving: Boolean,
    onCancel: () -> Unit,
    onSave: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(c.editBannerBg)
            .clipToBounds(),
    ) {
        Canvas(modifier = Modifier.matchParentSize()) {
            val stripeWidth = 14.dp.toPx()
            val spacing = 28.dp.toPx()
            val h = size.height
            var x = -h
            while (x < size.width + h) {
                drawLine(
                    color = c.editBannerStripe,
                    start = Offset(x, h),
                    end = Offset(x + h, 0f),
                    strokeWidth = stripeWidth,
                )
                x += spacing
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 10.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            IconButton(onClick = onCancel) {
                Icon(
                    imageVector = Icons.Rounded.Close,
                    contentDescription = s.cancel,
                    tint = c.editBannerText,
                    modifier = Modifier.size(23.dp),
                )
            }

            Text(
                text = title,
                color = c.editBannerText,
                fontSize = 20.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )

            Button(
                onClick = onSave,
                enabled = saveEnabled && !isSaving,
                shape = RoundedCornerShape(10.dp),
                colors = ButtonDefaults.buttonColors(
                    containerColor = c.accentButtonBg,
                    contentColor = c.accentButtonFg,
                    disabledContainerColor = c.accentButtonBg.copy(alpha = 0.4f),
                    disabledContentColor = c.accentButtonFg.copy(alpha = 0.6f),
                ),
                contentPadding = PaddingValues(horizontal = 18.dp, vertical = 8.dp),
                modifier = Modifier.height(40.dp),
            ) {
                if (isSaving) {
                    CircularProgressIndicator(
                        color = Color.White,
                        strokeWidth = 2.dp,
                        modifier = Modifier.size(16.dp),
                    )
                } else {
                    Text(s.save, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

/**
 * Clean circular Password Strength Donut Ring.
 */
@Composable
fun StrengthDonutRing(
    score: Int,
    color: Color,
    size: Dp = 18.dp,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val sweep = ((score + 1) / 5f).coerceIn(0.2f, 1f) * 360f
    Canvas(modifier = modifier.size(size)) {
        val strokeW = 3.dp.toPx()
        val inset = strokeW / 2f
        val arcSize = Size(this.size.width - strokeW, this.size.height - strokeW)
        drawArc(
            color = c.divider,
            startAngle = 0f,
            sweepAngle = 360f,
            useCenter = false,
            topLeft = Offset(inset, inset),
            size = arcSize,
            style = Stroke(width = strokeW),
        )
        drawArc(
            color = color,
            startAngle = -90f,
            sweepAngle = sweep,
            useCenter = false,
            topLeft = Offset(inset, inset),
            size = arcSize,
            style = Stroke(width = strokeW, cap = StrokeCap.Round),
        )
    }
}

@Composable
fun OnePassChip(
    label: String,
    selected: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    Surface(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .clickable(onClick = onClick),
        shape = RoundedCornerShape(10.dp),
        color = if (selected) c.accentButtonBg else c.surfaceElevated,
        border = if (selected) null else BorderStroke(0.8.dp, c.divider),
    ) {
        Text(
            text = label,
            color = if (selected) Color.White else c.textPrimary,
            fontSize = 13.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp),
            maxLines = 1,
        )
    }
}

/**
 * Canonical OpenVault circular metallic Cobalt Vault Dial (shared with UnlockScreen & Chrome Extension):
 * - Outer silver/white beveled ring
 * - Cobalt-to-sky gradient ring
 * - Soft recessed silver center disc
 * - Rotating notched dark-navy keyhole bolt (0° -> 90° clockwise on unlock)
 */
@Composable
fun OpenVaultKeyholeDial(
    rotationDegrees: Float = 0f,
    showShadow: Boolean = true,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier) {
        val r = size.minDimension / 2f
        val center = Offset(size.width / 2f, size.height / 2f)

        if (showShadow) {
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(Color.Black.copy(alpha = 0.42f), Color.Transparent),
                    center = Offset(center.x, center.y + r * 0.08f),
                    radius = r * 1.08f,
                ),
                radius = r * 1.06f,
                center = Offset(center.x, center.y + r * 0.06f),
            )
        }

        // Outer polished silver/white ring
        drawCircle(
            brush = Brush.linearGradient(
                colors = listOf(Color(0xFFF8FAFC), Color(0xFFCBD5E1), Color(0xFFE2E8F0)),
                start = Offset(0f, 0f),
                end = Offset(size.width, size.height),
            ),
            radius = r * 0.96f,
            center = center,
        )

        // Inner Cobalt / Sapphire ring
        drawCircle(
            brush = Brush.linearGradient(
                colors = listOf(Color(0xFF1A56DB), Color(0xFF0C74F2), Color(0xFF60A5FA)),
                start = Offset(center.x, center.y - r),
                end = Offset(center.x, center.y + r),
            ),
            radius = r * 0.80f,
            center = center,
        )

        // Subtle sky-blue halo ring inside Cobalt
        drawCircle(
            color = Color(0xFF93C5FD).copy(alpha = 0.45f),
            radius = r * 0.66f,
            center = center,
            style = Stroke(width = r * 0.06f),
        )

        // Recessed bright center cylinder disc
        drawCircle(
            brush = Brush.linearGradient(
                colors = listOf(Color(0xFFFFFFFF), Color(0xFFE5ECF6)),
                start = Offset(center.x - r * 0.4f, center.y - r * 0.4f),
                end = Offset(center.x + r * 0.4f, center.y + r * 0.4f),
            ),
            radius = r * 0.56f,
            center = center,
        )

        // Notched dark-navy keyhole bolt (0° -> 90° clockwise on unlock)
        rotate(degrees = rotationDegrees, pivot = center) {
            val slotW = r * 0.25f
            val slotH = r * 0.72f
            val left = center.x - slotW / 2f
            val top = center.y - slotH / 2f

            drawRoundRect(
                color = Color(0xFF0F172A),
                topLeft = Offset(left, top),
                size = Size(slotW, slotH),
                cornerRadius = CornerRadius(slotW * 0.28f, slotW * 0.28f),
            )

            val notchPath = Path().apply {
                moveTo(left - 1f, center.y - slotH * 0.14f)
                lineTo(left + slotW * 0.42f, center.y - slotH * 0.04f)
                lineTo(left - 1f, center.y + slotH * 0.04f)
                close()
                moveTo(left + slotW + 1f, center.y + slotH * 0.02f)
                lineTo(left + slotW * 0.58f, center.y + slotH * 0.12f)
                lineTo(left + slotW + 1f, center.y + slotH * 0.22f)
                close()
            }
            drawPath(notchPath, color = Color(0xFFEAF0F7))
        }
    }
}

@Composable
fun OpenVaultBrandCrest(
    size: Dp = 56.dp,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(size * 0.25f)
    Box(
        modifier = modifier
            .size(size)
            .clip(shape)
            .background(
                Brush.linearGradient(
                    colors = listOf(Color(0xFF0C74F2), Color(0xFF0558C9)),
                ),
            ),
        contentAlignment = Alignment.Center,
    ) {
        OpenVaultKeyholeDial(
            showShadow = false,
            modifier = Modifier.fillMaxSize(0.76f),
        )
    }
}

@Composable
fun CategoryIconBadge(
    icon: ImageVector,
    tint: Color,
    background: Color,
    size: Dp = 34.dp,
    circular: Boolean = false,
) {
    val shape = if (circular) CircleShape else RoundedCornerShape(10.dp)
    Box(
        modifier = Modifier
            .size(size)
            .clip(shape)
            .background(background),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(size * 0.56f),
        )
    }
}

private val ITEM_ICON_COLORS = listOf(
    Color(0xFF0C74F2),
    Color(0xFF7C3AED),
    Color(0xFF0D9488),
    Color(0xFFD97706),
    Color(0xFFE11D48),
    Color(0xFF2563EB),
    Color(0xFF059669),
    Color(0xFFEA580C),
)

/**
 * 3-Tier 1Password-style rounded-square Item Icon:
 * 1) Custom user-uploaded image (E2EE compressed WebP stored in `_ov_icon`)
 * 2) Automatic cached Website Favicon (when enabled & login has a URL)
 * 3) Crisp brand-colored monogram / category icon fallback
 */
@Immutable
data class SecureNoteCategoryVisual(
    val icon: ImageVector,
    val tileColor: Color,
    val badgeIconTint: Color,
    val badgeBgColor: Color,
)

fun SecureNoteCategory.visual(): SecureNoteCategoryVisual = when (this) {
    SecureNoteCategory.NOTE -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Description,
        tileColor = Color(0xFFD97706),
        badgeIconTint = Color(0xFF2E1E04),
        badgeBgColor = Color(0xFFFBBF24),
    )
    SecureNoteCategory.SOFTWARE -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Terminal,
        tileColor = Color(0xFF0284C7),
        badgeIconTint = Color(0xFF075985),
        badgeBgColor = Color(0xFFBAE6FD),
    )
    SecureNoteCategory.PASSPORT -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Public,
        tileColor = Color(0xFF7C3AED),
        badgeIconTint = Color(0xFF4C1D95),
        badgeBgColor = Color(0xFFDDD6FE),
    )
    SecureNoteCategory.ID_CARD -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Badge,
        tileColor = Color(0xFF059669),
        badgeIconTint = Color(0xFF064E3B),
        badgeBgColor = Color(0xFFA7F3D0),
    )
    SecureNoteCategory.API_CREDENTIAL -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Api,
        tileColor = Color(0xFF4F46E5),
        badgeIconTint = Color(0xFF312E81),
        badgeBgColor = Color(0xFFC7D2FE),
    )
    SecureNoteCategory.DATABASE -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Storage,
        tileColor = Color(0xFF0891B2),
        badgeIconTint = Color(0xFF164E63),
        badgeBgColor = Color(0xFFA5F3FC),
    )
    SecureNoteCategory.SERVER -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Dns,
        tileColor = Color(0xFF475569),
        badgeIconTint = Color(0xFF0F172A),
        badgeBgColor = Color(0xFFCBD5E1),
    )
    SecureNoteCategory.SSH_KEY -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.VpnKey,
        tileColor = Color(0xFF0D9488),
        badgeIconTint = Color(0xFF134E4A),
        badgeBgColor = Color(0xFF99F6E4),
    )
    SecureNoteCategory.WIFI -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Wifi,
        tileColor = Color(0xFF2563EB),
        badgeIconTint = Color(0xFF1E3A8A),
        badgeBgColor = Color(0xFFBFDBFE),
    )
    SecureNoteCategory.BANK_ACCOUNT -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.AccountBalance,
        tileColor = Color(0xFF16A34A),
        badgeIconTint = Color(0xFF14532D),
        badgeBgColor = Color(0xFFBBF7D0),
    )
    SecureNoteCategory.CRYPTO_WALLET -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.AccountBalanceWallet,
        tileColor = Color(0xFFEA580C),
        badgeIconTint = Color(0xFF7C2D12),
        badgeBgColor = Color(0xFFFED7AA),
    )
    SecureNoteCategory.DRIVER_LICENSE -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.DirectionsCar,
        tileColor = Color(0xFF0284C7),
        badgeIconTint = Color(0xFF0C4A6E),
        badgeBgColor = Color(0xFFBAE6FD),
    )
    SecureNoteCategory.MEDICAL_RECORD -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.MedicalServices,
        tileColor = Color(0xFFDC2626),
        badgeIconTint = Color(0xFF7F1D1D),
        badgeBgColor = Color(0xFFFECACA),
    )
    SecureNoteCategory.MEMBERSHIP -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.CardMembership,
        tileColor = Color(0xFF9333EA),
        badgeIconTint = Color(0xFF581C87),
        badgeBgColor = Color(0xFFE9D5FF),
    )
    SecureNoteCategory.REWARD_PROGRAM -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Loyalty,
        tileColor = Color(0xFFD97706),
        badgeIconTint = Color(0xFF78350F),
        badgeBgColor = Color(0xFFFDE68A),
    )
    SecureNoteCategory.SSN -> SecureNoteCategoryVisual(
        icon = Icons.Rounded.Fingerprint,
        tileColor = Color(0xFFBE185D),
        badgeIconTint = Color(0xFF831843),
        badgeBgColor = Color(0xFFFBCFE8),
    )
}

@Composable
fun ItemIconTile(
    title: String,
    type: CipherType,
    size: Dp = 42.dp,
    secureNoteType: Int = 0,
    showFavoriteStar: Boolean = false,
    customIconBase64: String? = null,
    websiteUrl: String? = null,
    showDropdownBadge: Boolean = false,
    onClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val showWebsiteIcons = LocalShowWebsiteIcons.current
    val customBitmap = remember(customIconBase64) { IconLoader.decodeBase64Bitmap(customIconBase64) }
    val faviconBitmap = rememberWebsiteFavicon(
        websiteUrl = if (customBitmap == null && type == CipherType.LOGIN) websiteUrl else null,
        enabled = showWebsiteIcons,
        allowThirdParty = LocalAllowThirdPartyFavicons.current,
    )

    val noteCat = if (type == CipherType.SECURE_NOTE) SecureNoteCategory.fromCode(secureNoteType) else null
    val bgColor = when (type) {
        CipherType.LOGIN -> ITEM_ICON_COLORS[abs(title.hashCode()) % ITEM_ICON_COLORS.size]
        CipherType.CARD -> Color(0xFF0284C7)
        CipherType.SECURE_NOTE -> noteCat?.visual()?.tileColor ?: Color(0xFFD97706)
        CipherType.IDENTITY -> Color(0xFF22C55E)
    }
    val shape = RoundedCornerShape(size * 0.25f)

    Box(
        modifier = modifier
            .size(size)
            .let { if (onClick != null) it.clickable(onClick = onClick) else it },
    ) {
        when {
            customBitmap != null -> {
                Image(
                    bitmap = customBitmap,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .fillMaxSize()
                        .clip(shape),
                )
            }

            faviconBitmap != null -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .clip(shape)
                        .background(Color.White)
                        .padding(size * 0.14f),
                    contentAlignment = Alignment.Center,
                ) {
                    Image(
                        bitmap = faviconBitmap,
                        contentDescription = null,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }

            else -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .clip(shape)
                        .background(bgColor),
                    contentAlignment = Alignment.Center,
                ) {
                    when (type) {
                        CipherType.LOGIN -> {
                            val initials = title.trim()
                                .split(Regex("\\s+"))
                                .take(2)
                                .mapNotNull { it.firstOrNull()?.uppercaseChar() }
                                .joinToString("")
                                .ifBlank { "?" }
                            Text(
                                text = initials,
                                color = Color.White,
                                fontWeight = FontWeight.Bold,
                                fontSize = if (initials.length > 1) (size.value * 0.36f).sp else (size.value * 0.45f).sp,
                            )
                        }
                        CipherType.CARD -> Icon(
                            Icons.Rounded.CreditCard,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(size * 0.56f),
                        )
                        CipherType.SECURE_NOTE -> Icon(
                            noteCat?.visual()?.icon ?: Icons.Rounded.Description,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(size * 0.56f),
                        )
                        CipherType.IDENTITY -> Icon(
                            Icons.Rounded.Person,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(size * 0.56f),
                        )
                    }
                }
            }
        }

        if (showFavoriteStar && !showDropdownBadge) {
            Icon(
                imageVector = Icons.Rounded.Star,
                contentDescription = null,
                tint = Color(0xFFFBBF24),
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .size(15.dp),
            )
        }

        if (showDropdownBadge) {
            Box(
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .size(20.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(Color(0xFF1C1D1F))
                    .border(1.dp, Color(0xFF3E4148), RoundedCornerShape(6.dp)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.KeyboardArrowDown,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(15.dp),
                )
            }
        }
    }
}

/**
 * Clean 1Password 8 Android item row (auto-shows custom icon or real website favicon!).
 */
@Composable
fun OnePassItemRow(
    item: VaultItem,
    onClick: () -> Unit,
    showFavoriteBadge: Boolean = false,
    selected: Boolean = false,
) {
    val c = LocalOpenVaultColors.current
    val fold = LocalFoldableLayout.current
    val iconSize = if (fold.isNarrowCover) 40.dp else 42.dp

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .let {
                if (selected) {
                    it.padding(horizontal = 6.dp, vertical = 2.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(c.accentSoft)
                        .clickable(onClick = onClick)
                        .padding(horizontal = 10.dp, vertical = 10.dp)
                } else {
                    it.clickable(onClick = onClick)
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                }
            },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        ItemIconTile(
            title = item.name,
            type = item.type,
            size = iconSize,
            secureNoteType = item.secureNoteType,
            showFavoriteStar = showFavoriteBadge && item.favorite,
            customIconBase64 = item.customIconBase64,
            websiteUrl = item.primaryWebsiteUrl,
        )

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            Text(
                text = item.name,
                color = c.textPrimary,
                fontSize = if (fold.isNarrowCover) 16.sp else 16.5.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = item.primarySubtitle,
                color = c.textSecondary,
                fontSize = 14.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
fun TotpInlineCountdown(
    totp: TotpCode,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val arcColor = when {
        totp.remainingSeconds <= 5 -> c.danger
        totp.remainingSeconds <= 10 -> c.warning
        else -> c.success
    }
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Canvas(modifier = Modifier.size(16.dp)) {
            drawCircle(color = arcColor.copy(alpha = 0.22f))
            drawArc(
                color = arcColor,
                startAngle = -90f,
                sweepAngle = 360f * totp.progress.coerceIn(0f, 1f),
                useCenter = true,
            )
        }
        Text(
            text = "${totp.remainingSeconds}",
            color = arcColor,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            fontFamily = OpenVaultMonoFontFamily,
        )
    }
}

@Composable
fun TotpCountdownRing(
    totp: TotpCode,
    size: Dp = 40.dp,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    val ringColor = when {
        totp.remainingSeconds <= 5 -> c.danger
        totp.remainingSeconds <= 10 -> c.warning
        else -> c.success
    }
    Box(modifier = modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val strokeWidth = 3.dp.toPx()
            val arcSize = Size(this.size.width - strokeWidth, this.size.height - strokeWidth)
            val topLeft = Offset(strokeWidth / 2f, strokeWidth / 2f)

            drawArc(
                color = ringColor.copy(alpha = 0.2f),
                startAngle = 0f,
                sweepAngle = 360f,
                useCenter = false,
                topLeft = topLeft,
                size = arcSize,
                style = Stroke(width = strokeWidth),
            )
            drawArc(
                color = ringColor,
                startAngle = -90f,
                sweepAngle = 360f * totp.progress.coerceIn(0f, 1f),
                useCenter = false,
                topLeft = topLeft,
                size = arcSize,
                style = Stroke(width = strokeWidth, cap = StrokeCap.Round),
            )
        }
        Text(
            text = "${totp.remainingSeconds}",
            color = ringColor,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            fontFamily = OpenVaultMonoFontFamily,
        )
    }
}

@Composable
fun SyntaxColoredPasswordText(
    password: String,
    masked: Boolean = false,
    fontSize: TextUnit = 15.sp,
    maxLines: Int = 3,
    modifier: Modifier = Modifier,
) {
    val c = LocalOpenVaultColors.current
    if (masked) {
        Text(
            text = "•".repeat(password.length.coerceIn(8, 18)),
            color = c.textPrimary,
            fontFamily = OpenVaultMonoFontFamily,
            fontSize = fontSize,
            letterSpacing = 2.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = modifier,
        )
        return
    }

    val annotated = buildAnnotatedString {
        for (ch in password) {
            val color = when {
                ch.isDigit() -> c.passwordDigit
                !ch.isLetter() -> c.passwordSymbol
                else -> c.textPrimary
            }
            withStyle(
                SpanStyle(
                    color = color,
                    fontWeight = if (ch.isDigit() || !ch.isLetter()) FontWeight.SemiBold else FontWeight.Medium,
                ),
            ) {
                append(ch)
            }
        }
    }

    Text(
        text = annotated,
        fontFamily = OpenVaultMonoFontFamily,
        fontSize = fontSize,
        lineHeight = fontSize * 1.45f,
        maxLines = maxLines,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier,
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LargeTypePasswordDialog(
    title: String,
    password: String,
    onCopy: () -> Unit,
    onDismiss: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        OnePassCard(
            modifier = Modifier
                .widthIn(max = 520.dp)
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            cornerRadius = 18.dp,
            backgroundColor = c.surfaceElevated,
            borderColor = c.cardBorder,
            padding = PaddingValues(18.dp),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(s.largeType, color = c.textPrimary, fontSize = 19.sp, fontWeight = FontWeight.Bold)
                        Text("$title · ${password.length} ${if (s.isVi) "Ký Tự" else "Chars"}", color = c.textSecondary, fontSize = 13.5.sp)
                    }
                    IconButton(onClick = onCopy) {
                        Icon(Icons.Rounded.ContentCopy, contentDescription = s.copy, tint = c.accent)
                    }
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Rounded.Close, contentDescription = s.close, tint = c.textSecondary)
                    }
                }

                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    password.forEachIndexed { idx, ch ->
                        val color = when {
                            ch.isDigit() -> c.passwordDigit
                            !ch.isLetter() -> c.passwordSymbol
                            else -> c.textPrimary
                        }
                        Column(
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .background(c.surface)
                                .padding(horizontal = 9.dp, vertical = 6.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Text(
                                text = ch.toString(),
                                color = color,
                                fontFamily = OpenVaultMonoFontFamily,
                                fontSize = 21.sp,
                                fontWeight = FontWeight.Bold,
                            )
                            Text(text = "${idx + 1}", color = c.textMuted, fontSize = 10.sp)
                        }
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    LegendDot(if (s.isVi) "Chữ cái" else "Letters", c.textPrimary)
                    LegendDot(if (s.isVi) "Chữ số" else "Digits", c.passwordDigit)
                    LegendDot(if (s.isVi) "Ký tự đặc biệt" else "Symbols", c.passwordSymbol)
                }
            }
        }
    }
}

@Composable
private fun LegendDot(label: String, color: Color) {
    val c = LocalOpenVaultColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(modifier = Modifier.size(8.dp).clip(CircleShape).background(color))
        Text(text = label, color = c.textSecondary, fontSize = 11.5.sp)
    }
}
