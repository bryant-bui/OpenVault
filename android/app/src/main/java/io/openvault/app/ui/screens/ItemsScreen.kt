package io.openvault.app.ui.screens

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Badge
import androidx.compose.material.icons.rounded.CreditCard
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Inventory2
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.QrCode2
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Shield
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Terminal
import androidx.compose.material.icons.rounded.ViewAgenda
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.openvault.app.core.crypto.CipherType
import io.openvault.app.core.crypto.SecureNoteCategory
import io.openvault.app.core.crypto.VaultFolder
import io.openvault.app.core.crypto.VaultItem
import io.openvault.app.ui.components.CategoryIconBadge
import io.openvault.app.ui.components.HomeGreetingTopBar
import io.openvault.app.ui.components.OnePassCard
import io.openvault.app.ui.components.OnePassItemRow
import io.openvault.app.ui.components.OnePassSearchModeView
import io.openvault.app.ui.components.OpenVaultAmbientBackdrop
import io.openvault.app.ui.components.TrackFabScrollEffect
import io.openvault.app.ui.components.visual
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings

sealed interface ItemsScope {
    data object Root : ItemsScope
    data object AllItems : ItemsScope
    data object Favorites : ItemsScope
    data object Trash : ItemsScope
    data class Category(val type: CipherType) : ItemsScope
    data class NoteSubCategory(val category: SecureNoteCategory) : ItemsScope
    data class Folder(val folder: VaultFolder) : ItemsScope
}

@Composable
fun ItemsScreen(
    email: String,
    items: List<VaultItem>,
    folders: List<VaultFolder>,
    isSyncing: Boolean,
    isForeground: Boolean = true,
    selectedItemId: String? = null,
    onFabExpandedChange: (Boolean) -> Unit = {},
    onOpenAccounts: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenGenerator: () -> Unit,
    onOpenQrScanner: () -> Unit,
    onOpenTotpHub: () -> Unit,
    onSync: () -> Unit,
    onLock: () -> Unit,
    onSelectItem: (VaultItem) -> Unit,
    onCreateFolder: (String) -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    var scope by remember { mutableStateOf<ItemsScope>(ItemsScope.Root) }
    var searchActive by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var categoriesExpanded by remember { mutableStateOf(true) }
    var vaultsExpanded by remember { mutableStateOf(true) }
    var showNewFolderDialog by remember { mutableStateOf(false) }
    var newFolderName by remember { mutableStateOf("") }

    val rootListState = rememberLazyListState()
    val scopedListState = rememberLazyListState()

    // Ensure system edge-back from any sub-category, folder, All Items, Favorites or Trash returns to Items Root cleanly
    BackHandler(enabled = isForeground && !searchActive && scope != ItemsScope.Root) {
        scope = ItemsScope.Root
        query = ""
    }

    LaunchedEffect(scope) {
        onFabExpandedChange(true)
    }

    if (scope == ItemsScope.Root && query.isBlank()) {
        TrackFabScrollEffect(listState = rootListState, onExpandedChange = onFabExpandedChange)
    } else {
        TrackFabScrollEffect(listState = scopedListState, onExpandedChange = onFabExpandedChange)
    }

    val activeItems = remember(items) { items.filter { !it.isDeleted } }
    val trashItems = remember(items) { items.filter { it.isDeleted } }

    val listTitle = when (val sc = scope) {
        ItemsScope.Root -> s.tabItems
        ItemsScope.AllItems -> s.allItems
        ItemsScope.Favorites -> s.favorites
        ItemsScope.Trash -> s.recentlyDeleted
        is ItemsScope.Category -> sc.type.label(s.isVi)
        is ItemsScope.NoteSubCategory -> sc.category.label(s.isVi)
        is ItemsScope.Folder -> sc.folder.name
    }

    val filteredList = remember(items, scope, query) {
        val q = query.trim().lowercase()
        val base = when (val sc = scope) {
            ItemsScope.Root, ItemsScope.AllItems -> activeItems
            ItemsScope.Favorites -> activeItems.filter { it.favorite }
            ItemsScope.Trash -> trashItems
            is ItemsScope.Category -> activeItems.filter { it.type == sc.type }
            is ItemsScope.NoteSubCategory -> activeItems.filter {
                it.type == CipherType.SECURE_NOTE && it.secureNoteCategory == sc.category
            }
            is ItemsScope.Folder -> activeItems.filter { it.folderId == sc.folder.id }
        }
        if (q.isEmpty()) base
        else base.filter { item ->
            item.name.lowercase().contains(q) ||
                item.login?.username?.lowercase()?.contains(q) == true ||
                item.login?.uris?.any { it.uri.lowercase().contains(q) } == true ||
                item.notes.lowercase().contains(q)
        }
    }

    val bottomInset = if (fold.isTwoPane) 28.dp else 118.dp

    if (searchActive) {
        OnePassSearchModeView(
            email = email,
            query = query,
            onQueryChange = { query = it },
            placeholder = if (scope == ItemsScope.Root) s.searchAllItems else "${s.searchInPrefix}$listTitle",
            results = if (query.isBlank()) emptyList() else filteredList,
            selectedItemId = selectedItemId,
            onSelectItem = {
                searchActive = false
                query = ""
                onSelectItem(it)
            },
            onCloseSearch = {
                searchActive = false
                query = ""
            },
            onOpenSettings = onOpenSettings,
            onOpenGenerator = onOpenGenerator,
            onOpenQrScanner = onOpenQrScanner,
            onSync = onSync,
            onLock = onLock,
            isSyncing = isSyncing,
        )
        return
    }

    OpenVaultAmbientBackdrop(showDotGrid = true) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding(),
        ) {
            if (scope == ItemsScope.Root) {
                HomeGreetingTopBar(
                    email = email,
                    subtitle = s.personalVault,
                    title = s.itemsAndFoldersTitle,
                    onSearchActivated = { searchActive = true },
                    onOpenAccounts = onOpenAccounts,
                )
            } else {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(
                            horizontal = fold.horizontalPadding,
                            vertical = if (fold.isNarrowCover) 8.dp else 10.dp,
                        ),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconButton(
                        onClick = {
                            scope = ItemsScope.Root
                            query = ""
                        },
                        modifier = Modifier.size(38.dp),
                    ) {
                        Icon(
                            Icons.AutoMirrored.Rounded.ArrowBack,
                            contentDescription = s.back,
                            tint = c.textPrimary,
                            modifier = Modifier.size(24.dp),
                        )
                    }
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .padding(horizontal = 8.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text(
                            text = s.personalVault,
                            color = c.textSecondary,
                            fontSize = 13.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = "$listTitle (${filteredList.size})",
                            color = c.textPrimary,
                            fontSize = if (fold.isNarrowCover) 15.sp else 16.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    IconButton(
                        onClick = { searchActive = true },
                        modifier = Modifier.size(38.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Search,
                            contentDescription = s.searchInVault,
                            tint = c.textPrimary,
                            modifier = Modifier.size(24.dp),
                        )
                    }
                }
            }

            Box(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.TopCenter,
            ) {
                if (scope == ItemsScope.Root && query.isBlank()) {
                    LazyColumn(
                        state = rootListState,
                        modifier = Modifier
                            .widthIn(max = 680.dp)
                            .fillMaxSize(),
                        contentPadding = PaddingValues(
                            start = fold.horizontalPadding,
                            end = fold.horizontalPadding,
                            top = 4.dp,
                            bottom = bottomInset,
                        ),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        item(key = "header_all_items") {
                            ItemsSectionHeaderCard(
                                icon = Icons.Rounded.Inventory2,
                                iconTint = Color(0xFF041B35),
                                iconBg = Color(0xFF60A8FF),
                                title = "${s.allItems} · ${activeItems.size}",
                                trailingIcon = Icons.Rounded.ViewAgenda,
                                trailingTint = c.textSecondary,
                                onClick = { scope = ItemsScope.AllItems },
                            )
                        }

                        item(key = "header_categories") {
                            ItemsSectionHeaderCard(
                                icon = Icons.Rounded.GridView,
                                iconTint = Color(0xFF2E1065),
                                iconBg = Color(0xFFC4B5FD),
                                title = "${s.categories} (20)",
                                trailingIcon = if (categoriesExpanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                                trailingTint = c.textPrimary,
                                onClick = { categoriesExpanded = !categoriesExpanded },
                            )
                        }

                        if (categoriesExpanded) {
                            item(key = "cat_login") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Key,
                                    iconTint = Color(0xFF042F2E),
                                    iconBg = Color(0xFF5EEAD4),
                                    title = s.logins,
                                    count = activeItems.count { it.type == CipherType.LOGIN },
                                    onClick = { scope = ItemsScope.Category(CipherType.LOGIN) },
                                )
                            }
                            item(key = "cat_totp") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.QrCode2,
                                    iconTint = Color.White,
                                    iconBg = Color(0xFF6366F1),
                                    title = s.twoFactorCodes,
                                    count = activeItems.count { it.hasTotp },
                                    onClick = onOpenTotpHub,
                                )
                            }
                            item(key = "cat_card") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.CreditCard,
                                    iconTint = Color.White,
                                    iconBg = Color(0xFF0284C7),
                                    title = s.creditCards,
                                    count = activeItems.count { it.type == CipherType.CARD },
                                    onClick = { scope = ItemsScope.Category(CipherType.CARD) },
                                )
                            }
                            item(key = "cat_software") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Terminal,
                                    iconTint = Color(0xFF075985),
                                    iconBg = Color(0xFFBAE6FD),
                                    title = s.categorySoftware,
                                    count = activeItems.count {
                                        it.type == CipherType.SECURE_NOTE && it.secureNoteCategory == SecureNoteCategory.SOFTWARE
                                    },
                                    onClick = { scope = ItemsScope.NoteSubCategory(SecureNoteCategory.SOFTWARE) },
                                )
                            }
                            item(key = "cat_notes") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Description,
                                    iconTint = Color(0xFF2E1E04),
                                    iconBg = Color(0xFFFBBF24),
                                    title = s.categoryNotes,
                                    count = activeItems.count {
                                        it.type == CipherType.SECURE_NOTE && it.secureNoteCategory == SecureNoteCategory.NOTE
                                    },
                                    onClick = { scope = ItemsScope.NoteSubCategory(SecureNoteCategory.NOTE) },
                                )
                            }
                            item(key = "cat_passport") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Public,
                                    iconTint = Color(0xFF4C1D95),
                                    iconBg = Color(0xFFDDD6FE),
                                    title = s.categoryPassport,
                                    count = activeItems.count {
                                        it.type == CipherType.SECURE_NOTE && it.secureNoteCategory == SecureNoteCategory.PASSPORT
                                    },
                                    onClick = { scope = ItemsScope.NoteSubCategory(SecureNoteCategory.PASSPORT) },
                                )
                            }
                            item(key = "cat_id_card") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Badge,
                                    iconTint = Color(0xFF064E3B),
                                    iconBg = Color(0xFFA7F3D0),
                                    title = s.categoryIdCard,
                                    count = activeItems.count {
                                        it.type == CipherType.SECURE_NOTE && it.secureNoteCategory == SecureNoteCategory.ID_CARD
                                    },
                                    onClick = { scope = ItemsScope.NoteSubCategory(SecureNoteCategory.ID_CARD) },
                                )
                            }
                            item(key = "cat_identity") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Person,
                                    iconTint = Color(0xFF042F1A),
                                    iconBg = Color(0xFF4ADE80),
                                    title = s.identities,
                                    count = activeItems.count { it.type == CipherType.IDENTITY },
                                    onClick = { scope = ItemsScope.Category(CipherType.IDENTITY) },
                                )
                            }
                            val extraCategories = SecureNoteCategory.entries.filter { it.typeCode >= 4 }
                            items(extraCategories, key = { "cat_${it.name}" }) { cat ->
                                val v = cat.visual()
                                ItemsDirectoryRowCard(
                                    icon = v.icon,
                                    iconTint = v.badgeIconTint,
                                    iconBg = v.badgeBgColor,
                                    title = cat.label(s.isVi),
                                    count = activeItems.count {
                                        it.type == CipherType.SECURE_NOTE && it.secureNoteCategory == cat
                                    },
                                    onClick = { scope = ItemsScope.NoteSubCategory(cat) },
                                )
                            }
                        }

                        item(key = "header_vaults") {
                            ItemsSectionHeaderCard(
                                icon = Icons.Rounded.Folder,
                                iconTint = Color(0xFF0D1E36),
                                iconBg = Color(0xFF93C5FD),
                                title = s.vaultsAndFolders,
                                trailingIcon = if (vaultsExpanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                                trailingTint = c.textPrimary,
                                onClick = { vaultsExpanded = !vaultsExpanded },
                            )
                        }

                        if (vaultsExpanded) {
                            item(key = "vault_personal") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Shield,
                                    iconTint = Color(0xFF0D1E36),
                                    iconBg = Color(0xFF93C5FD),
                                    title = s.personalVault,
                                    count = activeItems.size,
                                    circular = true,
                                    onClick = { scope = ItemsScope.AllItems },
                                )
                            }
                            items(folders, key = { "folder_${it.id}" }) { folder ->
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Folder,
                                    iconTint = Color.White,
                                    iconBg = Color(0xFF475569),
                                    title = folder.name,
                                    count = activeItems.count { it.folderId == folder.id },
                                    onClick = { scope = ItemsScope.Folder(folder) },
                                )
                            }
                            item(key = "action_new_folder") {
                                ItemsDirectoryRowCard(
                                    icon = Icons.Rounded.Add,
                                    iconTint = c.accent,
                                    iconBg = c.accentSoft,
                                    title = "+ ${s.newFolder}",
                                    count = 0,
                                    titleColor = c.navActiveContent,
                                    onClick = { showNewFolderDialog = true },
                                )
                            }
                        }

                        item(key = "header_favorites") {
                            ItemsSectionHeaderCard(
                                icon = Icons.Rounded.Star,
                                iconTint = Color(0xFF1F1604),
                                iconBg = Color(0xFFFBBF24),
                                title = "${s.favorites} · ${activeItems.count { it.favorite }}",
                                trailingIcon = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                                trailingTint = c.textSecondary,
                                onClick = { scope = ItemsScope.Favorites },
                            )
                        }

                        item(key = "row_trash") {
                            ItemsDirectoryRowCard(
                                icon = Icons.Rounded.DeleteOutline,
                                iconTint = Color(0xFF1A1C20),
                                iconBg = Color(0xFF9CA3AF),
                                title = s.recentlyDeleted,
                                count = trashItems.size,
                                onClick = { scope = ItemsScope.Trash },
                            )
                        }
                    }
                } else {
                    LazyColumn(
                        state = scopedListState,
                        modifier = Modifier
                            .widthIn(max = 680.dp)
                            .fillMaxSize(),
                        contentPadding = PaddingValues(
                            start = fold.horizontalPadding,
                            end = fold.horizontalPadding,
                            top = 4.dp,
                            bottom = bottomInset,
                        ),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        item {
                            if (filteredList.isEmpty()) {
                                OnePassCard(
                                    modifier = Modifier.fillMaxWidth(),
                                    cornerRadius = 16.dp,
                                    backgroundColor = c.midnightCard,
                                    borderColor = c.midnightBorder,
                                ) {
                                    Text(
                                        text = "${s.emptyFolderPrefix} \"$listTitle\".",
                                        color = c.textSecondary,
                                        fontSize = 15.5.sp,
                                    )
                                }
                            } else {
                                OnePassCard(
                                    modifier = Modifier.fillMaxWidth(),
                                    cornerRadius = 16.dp,
                                    backgroundColor = c.midnightCard,
                                    borderColor = c.midnightBorder,
                                    padding = PaddingValues(vertical = 6.dp),
                                ) {
                                    Column {
                                        filteredList.forEachIndexed { idx, item ->
                                            if (idx > 0) {
                                                HorizontalDivider(
                                                    color = c.midnightBorder,
                                                    thickness = 0.6.dp,
                                                    modifier = Modifier.padding(horizontal = 16.dp),
                                                )
                                            }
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
        }
    }

    if (showNewFolderDialog) {
        AlertDialog(
            onDismissRequest = { showNewFolderDialog = false },
            containerColor = c.midnightSheet,
            title = { Text(s.createFolderTitle, color = c.textPrimary, fontWeight = FontWeight.Bold) },
            text = {
                OutlinedTextField(
                    value = newFolderName,
                    onValueChange = { newFolderName = it },
                    label = { Text(s.folderNameLabel) },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedContainerColor = c.inputFill,
                        unfocusedContainerColor = c.inputFill,
                        focusedBorderColor = c.accent,
                        unfocusedBorderColor = c.midnightBorder,
                        focusedTextColor = c.textPrimary,
                        unfocusedTextColor = c.textPrimary,
                        focusedLabelColor = c.accent,
                        unfocusedLabelColor = c.textSecondary,
                        cursorColor = c.accent,
                    ),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        val trimmed = newFolderName.trim()
                        if (trimmed.isNotEmpty()) {
                            onCreateFolder(trimmed)
                            newFolderName = ""
                            showNewFolderDialog = false
                        }
                    },
                ) {
                    Text(s.create, color = c.accent, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showNewFolderDialog = false }) {
                    Text(s.cancel, color = c.textSecondary)
                }
            },
        )
    }
}

@Composable
private fun ItemsSectionHeaderCard(
    icon: ImageVector,
    iconTint: Color,
    iconBg: Color,
    title: String,
    trailingIcon: ImageVector,
    trailingTint: Color,
    onClick: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    OnePassCard(
        modifier = Modifier.fillMaxWidth(),
        cornerRadius = 16.dp,
        backgroundColor = c.midnightCard,
        borderColor = c.midnightBorder,
        padding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        onClick = onClick,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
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
                fontSize = 16.5.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Icon(
                imageVector = trailingIcon,
                contentDescription = null,
                tint = trailingTint,
                modifier = Modifier.size(22.dp),
            )
        }
    }
}

@Composable
private fun ItemsDirectoryRowCard(
    icon: ImageVector,
    iconTint: Color,
    iconBg: Color,
    title: String,
    count: Int,
    circular: Boolean = false,
    titleColor: Color? = null,
    onClick: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    OnePassCard(
        modifier = Modifier.fillMaxWidth(),
        cornerRadius = 14.dp,
        backgroundColor = c.midnightCard,
        borderColor = c.midnightBorder,
        padding = PaddingValues(horizontal = 14.dp, vertical = 11.dp),
        onClick = onClick,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            CategoryIconBadge(
                icon = icon,
                tint = iconTint,
                background = iconBg,
                size = 38.dp,
                circular = circular,
            )
            Text(
                text = title,
                color = titleColor ?: c.textPrimary,
                fontSize = 15.5.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            if (count > 0) {
                Text(
                    text = count.toString(),
                    color = c.textSecondary,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Medium,
                )
            }
        }
    }
}
