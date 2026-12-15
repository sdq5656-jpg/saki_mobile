#!/usr/bin/env python3
"""
Configures iOS and Android platform files after `flutter create`.
Safe to run repeatedly (idempotent).
"""
import os
import plistlib
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def configure_ios() -> None:
    ios_runner = ROOT / "ios" / "Runner"
    info_plist_path = ios_runner / "Info.plist"
    if not info_plist_path.exists():
        print("[iOS] Info.plist not found, skipping iOS config.")
        return

    with info_plist_path.open("rb") as f:
        plist = plistlib.load(f)

    plist["CFBundleDisplayName"] = "SAKI Mobile"
    plist["CFBundleName"] = "SAKI Mobile"
    plist["NSPhotoLibraryUsageDescription"] = (
        "SAKI Mobile 需要访问您的相册，以便向事项条目附带图片。"
    )
    plist["NSMicrophoneUsageDescription"] = (
        "SAKI Mobile 需要访问您的麦克风，以便长按录制语音附件。"
    )
    plist["UIStatusBarStyle"] = "UIStatusBarStyleLightContent"
    plist["UIViewControllerBasedStatusBarAppearance"] = False
    plist["LSSupportsOpeningDocumentsInPlace"] = True

    with info_plist_path.open("wb") as f:
        plistlib.dump(plist, f)
    print("[iOS] Updated Info.plist")

    # Copy unmodified skynet.png into LaunchImage.imageset
    launch_img_dir = ios_runner / "Assets.xcassets" / "LaunchImage.imageset"
    src_logo = ROOT / "assets" / "icon" / "skynet.png"
    if launch_img_dir.exists() and src_logo.exists():
        for name in ("LaunchImage.png", "LaunchImage@2x.png", "LaunchImage@3x.png"):
            shutil.copyfile(src_logo, launch_img_dir / name)
        print("[iOS] Updated LaunchImage.imageset with unmodified skynet.png")

    # Configure dark near-black LaunchScreen.storyboard with logo + Japanese tagline
    storyboard_path = ios_runner / "Base.lproj" / "LaunchScreen.storyboard"
    if storyboard_path.exists():
        storyboard_xml = """<?xml version="1.0" encoding="UTF-8"?>
<document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" toolsVersion="21507" targetRuntime="iOS.CocoaTouch" propertyAccessControl="none" useAutolayout="YES" launchScreen="YES" useTraitCollections="YES" colorMatched="YES" initialViewController="01J-lp-oVM">
    <device id="retina6_1" orientation="portrait" appearance="dark"/>
    <dependencies>
        <deployment identifier="iOS"/>
        <plugIn identifier="com.apple.InterfaceBuilder.IBCocoaTouchPlugin" version="21505"/>
        <capability name="documents saved in the Xcode 8 format" minToolsVersion="8.0"/>
    </dependencies>
    <scenes>
        <scene sceneID="EHf-IW-A2E">
            <objects>
                <viewController id="01J-lp-oVM" sceneMemberID="viewController">
                    <layoutGuides>
                        <viewControllerLayoutGuide type="top" id="Ydg-fD-yQy"/>
                        <viewControllerLayoutGuide type="bottom" id="xbc-2k-c8Z"/>
                    </layoutGuides>
                    <view key="view" contentMode="scaleToFill" id="Ze5-6b-2t3">
                        <rect key="frame" x="0.0" y="0.0" width="414" height="896"/>
                        <autoresizingMask key="autoresizingMask" widthSizable="YES" heightSizable="YES"/>
                        <subviews>
                            <imageView opaque="NO" clipsSubviews="YES" multipleTouchEnabled="YES" contentMode="scaleAspectFit" image="LaunchImage" translatesAutoresizingMaskIntoConstraints="NO" id="YRO-k0-Ey4">
                                <rect key="frame" x="87" y="348" width="240" height="150"/>
                                <constraints>
                                    <constraint firstAttribute="width" constant="240" id="img-w"/>
                                    <constraint firstAttribute="height" constant="150" id="img-h"/>
                                </constraints>
                            </imageView>
                            <label opaque="NO" userInteractionEnabled="NO" contentMode="left" horizontalHuggingPriority="251" verticalHuggingPriority="251" text="我、忘却を恐れるなかれ" textAlignment="center" lineBreakMode="tailTruncation" baselineAdjustment="alignBaselines" adjustsFontSizeToFit="NO" translatesAutoresizingMaskIntoConstraints="NO" id="saki-lbl-1">
                                <rect key="frame" x="20" y="522" width="374" height="24"/>
                                <fontDescription key="fontDescription" type="system" pointSize="16"/>
                                <color key="textColor" red="0.0" green="0.89803921568627454" blue="1.0" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
                                <nil key="highlightedColor"/>
                            </label>
                        </subviews>
                        <color key="backgroundColor" red="0.019607843137254902" green="0.031372549019607843" blue="0.050980392156862744" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
                        <constraints>
                            <constraint firstItem="YRO-k0-Ey4" firstAttribute="centerX" secondItem="Ze5-6b-2t3" secondAttribute="centerX" id="c-x"/>
                            <constraint firstItem="YRO-k0-Ey4" firstAttribute="centerY" secondItem="Ze5-6b-2t3" secondAttribute="centerY" constant="-25" id="c-y"/>
                            <constraint firstItem="saki-lbl-1" firstAttribute="top" secondItem="YRO-k0-Ey4" secondAttribute="bottom" constant="24" id="l-top"/>
                            <constraint firstItem="saki-lbl-1" firstAttribute="leading" secondItem="Ze5-6b-2t3" secondAttribute="leading" constant="20" id="l-lead"/>
                            <constraint firstAttribute="trailing" secondItem="saki-lbl-1" secondAttribute="trailing" constant="20" id="l-trail"/>
                        </constraints>
                    </view>
                </viewController>
                <placeholder placeholderIdentifier="IBFirstResponder" id="iYj-Kq-Ea1" userLabel="First Responder" sceneMemberID="firstResponder"/>
            </objects>
            <point key="canvasLocation" x="53" y="375"/>
        </scene>
    </scenes>
    <resources>
        <image name="LaunchImage" width="512" height="256"/>
    </resources>
</document>
"""
        storyboard_path.write_text(storyboard_xml, encoding="utf-8")
        print("[iOS] Updated LaunchScreen.storyboard")


def configure_android() -> None:
    manifest_path = ROOT / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    if not manifest_path.exists():
        print("[Android] AndroidManifest.xml not found, skipping Android config.")
        return

    manifest = manifest_path.read_text(encoding="utf-8")
    manifest = re.sub(
        r'android:label="[^"]*"',
        'android:label="SAKI Mobile"',
        manifest,
        count=1,
    )

    permissions = [
        "android.permission.RECORD_AUDIO",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.SCHEDULE_EXACT_ALARM",
        "android.permission.USE_EXACT_ALARM",
        "android.permission.RECEIVE_BOOT_COMPLETED",
        "android.permission.VIBRATE",
        "android.permission.WAKE_LOCK",
    ]
    perm_lines = []
    for perm in permissions:
        if perm not in manifest:
            perm_lines.append(f'    <uses-permission android:name="{perm}"/>')
    if perm_lines:
        manifest = manifest.replace(
            "<application",
            "\n".join(perm_lines) + "\n    <application",
            1,
        )

    # Register flutter_local_notifications broadcast receivers so scheduled
    # alarms actually fire when AlarmManager triggers (and survive reboot).
    if "ScheduledNotificationReceiver" not in manifest:
        receivers = """        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
    </application>"""
        manifest = manifest.replace("</application>", receivers, 1)

    manifest_path.write_text(manifest, encoding="utf-8")
    print("[Android] Updated AndroidManifest.xml")

    # Copy alarm sound to res/raw/saki_alarm.wav and keep it from R8 resource shrinking
    raw_dir = ROOT / "android" / "app" / "src" / "main" / "res" / "raw"
    raw_dir.mkdir(parents=True, exist_ok=True)
    src_sound = ROOT / "assets" / "sounds" / "saki_alarm.wav"
    if src_sound.exists():
        shutil.copyfile(src_sound, raw_dir / "saki_alarm.wav")
        keep_xml = (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<resources xmlns:tools="http://schemas.android.com/tools"\n'
            '    tools:keep="@raw/saki_alarm" />\n'
        )
        (raw_dir / "keep.xml").write_text(keep_xml, encoding="utf-8")
        print("[Android] Copied saki_alarm.wav and wrote res/raw/keep.xml")

    # Write ProGuard / R8 full-mode keep rules so ScheduledNotificationReceiver
    # can deserialize NotificationDetails via Gson in Release builds without crashing.
    proguard_path = ROOT / "android" / "app" / "proguard-rules.pro"
    proguard_rules = (
        "-keepattributes Signature\n"
        "-keepattributes *Annotation*\n"
        "-keepattributes EnclosingMethod\n"
        "-keepattributes InnerClasses\n"
        "-keep class com.dexterous.** { *; }\n"
        "-keep class com.google.gson.** { *; }\n"
        "-keep class * extends com.google.gson.TypeAdapter\n"
        "-keep class * extends com.google.gson.reflect.TypeToken\n"
    )
    proguard_path.write_text(proguard_rules, encoding="utf-8")
    print("[Android] Wrote proguard-rules.pro for flutter_local_notifications + Gson")

    # Enable coreLibraryDesugaring, minSdk=23, and proguard-rules.pro
    gradle_kts = ROOT / "android" / "app" / "build.gradle.kts"
    gradle_groovy = ROOT / "android" / "app" / "build.gradle"

    if gradle_kts.exists():
        txt = gradle_kts.read_text(encoding="utf-8")
        txt = txt.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        if "proguard-rules.pro" not in txt:
            txt = txt.replace(
                "release {",
                'release {\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                1,
            )
        if "isCoreLibraryDesugaringEnabled" not in txt:
            txt = txt.replace(
                "compileOptions {",
                "compileOptions {\n        isCoreLibraryDesugaringEnabled = true",
                1,
            )
            txt += (
                '\ndependencies {\n'
                '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
                '}\n'
            )
        gradle_kts.write_text(txt, encoding="utf-8")
        print("[Android] Configured minSdk=23, proguard-rules.pro, and coreLibraryDesugaring in build.gradle.kts")
    elif gradle_groovy.exists():
        txt = gradle_groovy.read_text(encoding="utf-8")
        txt = txt.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        txt = txt.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 23")
        if "proguard-rules.pro" not in txt:
            txt = txt.replace(
                "release {",
                'release {\n            proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"',
                1,
            )
        if "coreLibraryDesugaringEnabled" not in txt:
            txt = txt.replace(
                "compileOptions {",
                "compileOptions {\n        coreLibraryDesugaringEnabled true",
                1,
            )
            txt += (
                '\ndependencies {\n'
                '    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.1.4"\n'
                '}\n'
            )
        gradle_groovy.write_text(txt, encoding="utf-8")
        print("[Android] Configured minSdk=23, proguard-rules.pro, and coreLibraryDesugaring in build.gradle")


if __name__ == "__main__":
    configure_ios()
    configure_android()
    print("Platform configuration complete.")
