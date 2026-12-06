package io.openvault.app.ui.screens

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.openvault.app.R
import io.openvault.app.ui.components.OpenVaultAmbientBackdrop
import io.openvault.app.ui.components.OpenVaultBrandCrest
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings
import kotlinx.coroutines.launch

/**
 * 5-Slide First-Launch Welcome / Onboarding Carousel (matching Images 21–25):
 * 1. Welcome to OpenVault
 * 2. Simple sign-in
 * 3. Access from anywhere
 * 4. More than just passwords
 * 5. Secure by design
 *
 * Also replayable from Settings -> About -> Welcome Tour with previewOnly = true.
 */
@Composable
fun OnboardingScreen(
    previewOnly: Boolean = false,
    onCreateAccount: () -> Unit = {},
    onSignIn: () -> Unit = {},
    onClosePreview: () -> Unit = {},
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    val scope = rememberCoroutineScope()
    val pagerState = rememberPagerState(pageCount = { 5 })

    OpenVaultAmbientBackdrop(showDotGrid = true) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding(),
        ) {
            if (previewOnly) {
                IconButton(
                    onClick = onClosePreview,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(12.dp),
                ) {
                    Icon(Icons.Rounded.Close, contentDescription = s.close, tint = c.textPrimary)
                }
            }

            Column(
                modifier = Modifier.fillMaxSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth(),
                ) { page ->
                    Box(
                        modifier = Modifier.fillMaxSize(),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(
                            modifier = Modifier
                                .widthIn(max = 460.dp)
                                .fillMaxWidth()
                                .padding(horizontal = if (fold.isNarrowCover) 22.dp else 32.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center,
                        ) {
                            when (page) {
                                0 -> SlideWelcomeBrand(isVi = s.isVi)
                                1 -> SlideFeaturePage(
                                    title = if (s.isVi) "Đăng nhập cực nhanh" else "Simple sign-in",
                                    subtitle = if (s.isVi) {
                                        "Tạo mật khẩu mạnh tức thì và đăng nhập chỉ với một chạm."
                                    } else {
                                        "Quickly create strong passwords and log in with a tap."
                                    },
                                ) {
                                    OnboardingArtworkImage(
                                        drawableRes = R.drawable.onboarding_art_simple_signin,
                                        isNarrowCover = fold.isNarrowCover,
                                    )
                                }

                                2 -> SlideFeaturePage(
                                    title = if (s.isVi) "Truy cập mọi nơi" else "Access from anywhere",
                                    subtitle = if (s.isVi) {
                                        "Tự động đồng bộ mọi tài khoản trên điện thoại, máy tính bảng và trình duyệt."
                                    } else {
                                        "Keep everything at your fingertips on all your favourite devices."
                                    },
                                ) {
                                    OnboardingArtworkImage(
                                        drawableRes = R.drawable.onboarding_art_access_anywhere,
                                        isNarrowCover = fold.isNarrowCover,
                                    )
                                }

                                3 -> SlideFeaturePage(
                                    title = if (s.isVi) "Không chỉ là mật khẩu" else "More than just passwords",
                                    subtitle = if (s.isVi) {
                                        "Lưu trữ an toàn thẻ tín dụng, danh tính, mã 2FA, passkey và ghi chú bảo mật."
                                    } else {
                                        "Safely store credit cards, identities, passkeys, documents, and more."
                                    },
                                ) {
                                    OnboardingArtworkImage(
                                        drawableRes = R.drawable.onboarding_art_more_than_passwords,
                                        isNarrowCover = fold.isNarrowCover,
                                    )
                                }

                                4 -> SlideFeaturePage(
                                    title = if (s.isVi) "Bảo mật ngay từ thiết kế" else "Secure by design",
                                    subtitle = if (s.isVi) {
                                        "Mã hóa Zero-Knowledge đầu cuối AES-256 & Argon2id giữ bí mật luôn an toàn."
                                    } else {
                                        "Industry-leading Zero-Knowledge encryption keeps your secrets safe."
                                    },
                                ) {
                                    OnboardingArtworkImage(
                                        drawableRes = R.drawable.onboarding_art_secure_by_design,
                                        isNarrowCover = fold.isNarrowCover,
                                    )
                                }
                            }
                        }
                    }
                }

                // Bottom Pager Dots + Single Primary Action directly on Ambient Backdrop (Frames 01-05)
                Column(
                    modifier = Modifier
                        .widthIn(max = 460.dp)
                        .fillMaxWidth()
                        .navigationBarsPadding()
                        .padding(horizontal = 20.dp)
                        .padding(bottom = 18.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(18.dp),
                ) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        repeat(5) { idx ->
                            val active = pagerState.currentPage == idx
                            Box(
                                modifier = Modifier
                                    .size(if (active) 9.dp else 8.dp)
                                    .clip(CircleShape)
                                    .background(
                                        if (active) c.textPrimary
                                        else c.textMuted.copy(alpha = 0.45f),
                                    ),
                            )
                        }
                    }

                    val currentPage = pagerState.currentPage
                    Button(
                        onClick = {
                            when {
                                previewOnly -> onClosePreview()
                                currentPage < 4 -> scope.launch { pagerState.animateScrollToPage(currentPage + 1) }
                                else -> onCreateAccount()
                            }
                        },
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = c.accentButtonBg,
                            contentColor = c.accentButtonFg,
                        ),
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(48.dp),
                    ) {
                        when {
                            previewOnly -> {
                                Text(
                                    text = s.done,
                                    fontSize = 15.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                            currentPage == 0 -> {
                                Text(
                                    text = s.getStarted,
                                    fontSize = 15.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                            currentPage < 4 -> {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Text(
                                        text = s.nextStep,
                                        fontSize = 15.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                    Icon(
                                        imageVector = Icons.AutoMirrored.Rounded.ArrowForward,
                                        contentDescription = null,
                                        modifier = Modifier.size(18.dp),
                                    )
                                }
                            }
                            else -> {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Text(
                                        text = s.createNewAccountCta,
                                        fontSize = 15.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                    Icon(
                                        imageVector = Icons.AutoMirrored.Rounded.ArrowForward,
                                        contentDescription = null,
                                        modifier = Modifier.size(18.dp),
                                    )
                                }
                            }
                        }
                    }

                    if (!previewOnly) {
                        Row(
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .clickable(onClick = onSignIn)
                                .padding(horizontal = 8.dp, vertical = 4.dp),
                        ) {
                            Text(
                                text = "${s.alreadyHaveAccount} ",
                                color = c.textSecondary,
                                fontSize = 13.sp,
                            )
                            Text(
                                text = s.signInAction,
                                color = c.accent,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SlideWelcomeBrand(isVi: Boolean) {
    val c = LocalOpenVaultColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(
            text = if (isVi) "Chào mừng đến với" else "Welcome to",
            color = c.textPrimary,
            fontSize = 18.sp,
            fontWeight = FontWeight.SemiBold,
        )
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            OpenVaultBrandCrest(size = 44.dp)
            Text(
                text = "OpenVault",
                color = c.textPrimary,
                fontSize = 33.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.8).sp,
            )
        }
    }
}

@Composable
private fun SlideFeaturePage(
    title: String,
    subtitle: String,
    artwork: @Composable () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(26.dp),
    ) {
        artwork()
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(
                text = title,
                color = c.textPrimary,
                fontSize = 27.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.5).sp,
                textAlign = TextAlign.Center,
                lineHeight = 32.sp,
            )
            Text(
                text = subtitle,
                color = c.textSecondary,
                fontSize = 14.5.sp,
                lineHeight = 20.sp,
                textAlign = TextAlign.Center,
            )
        }
    }
}

@Composable
private fun OnboardingArtworkImage(
    @DrawableRes drawableRes: Int,
    isNarrowCover: Boolean,
) {
    Image(
        painter = painterResource(id = drawableRes),
        contentDescription = null,
        contentScale = ContentScale.Fit,
        modifier = Modifier.size(
            width = if (isNarrowCover) 224.dp else 260.dp,
            height = if (isNarrowCover) 196.dp else 230.dp,
        ),
    )
}
