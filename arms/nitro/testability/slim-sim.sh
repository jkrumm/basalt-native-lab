#!/usr/bin/env bash
# slim-sim.sh: before the testability simulator's first boot, switch off the background services the tests never use.
# For a hosted Mac (arm-nitro.yml): a fresh iOS 27 simulator on its 3 cores indexes, renders widgets and wallpapers and
# runs Siri, health and iCloud daemons for over 40 minutes, and the tests starve. Not for the dev host, whose simulator is
# shared. launchd_sim reads the list at boot from the device's disabled.plist on the host (the way Chromium's
# iossim_util.py does it), so a booted simulator is refused.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true ]] || { echo "slim-sim.sh: for a hosted Mac only" >&2; exit 1; }
sim="${SWIFT_SIM:-iPhone 17}"
services="
  com.apple.activitysharingd
  com.apple.addressbooksyncd
  com.apple.ap.adprivacyd
  com.apple.ap.promotedcontentd
  com.apple.appconduitd
  com.apple.AssetCacheLocatorService
  com.apple.assetsd
  com.apple.assetsd.nebulad
  com.apple.assistant_cdmd
  com.apple.assistant_service
  com.apple.assistantd
  com.apple.AuthenticationServicesCore.AuthenticationServicesAgent
  com.apple.avatarsd
  com.apple.biomed
  com.apple.biomesyncd
  com.apple.brook.brookcompaniond
  com.apple.bulletindistributord
  com.apple.calaccessd
  com.apple.callintelligenced
  com.apple.carkitd
  com.apple.chronod
  com.apple.ClipServices.clipserviced
  com.apple.cloudd
  com.apple.communicationtrustd
  com.apple.companionappd
  com.apple.companionfindlocallyd
  com.apple.companionmessagesd
  com.apple.contacts.postersyncd
  com.apple.coreidvd
  com.apple.corespeechd
  com.apple.corespotlightservice
  com.apple.countryd
  com.apple.dataaccess.dataaccessd
  com.apple.deviceaccessd
  com.apple.devicesharingd
  com.apple.diagnosticextensionsd
  com.apple.dmd
  com.apple.donotdisturbd
  com.apple.email.maild
  com.apple.eventkitsyncd
  com.apple.familycircled
  com.apple.FamilyControlsAgent
  com.apple.featureaccessd
  com.apple.fileindexerd
  com.apple.FileProvider
  com.apple.financed
  com.apple.findmy.findmylocated
  com.apple.finhealthd
  com.apple.fitnesscoachingd
  com.apple.fitnessintelligenced
  com.apple.followupd
  com.apple.GameController.gamecontrollerd
  com.apple.generativeexperiencesd
  com.apple.GenerativeFunctions.agentstored
  com.apple.geod
  com.apple.GeoServices.MapsOfflineServices
  com.apple.healthappd
  com.apple.healthcontentd
  com.apple.healthd
  com.apple.healtheventsd
  com.apple.healthrecordsd
  com.apple.homed
  com.apple.homeeventsd
  com.apple.icloudmailagent
  com.apple.ind
  com.apple.intelligencecontextd
  com.apple.intelligenceflowd
  com.apple.intelligenceplatformd
  com.apple.intelligencetasksd
  com.apple.jetpackassetd
  com.apple.knowledgeconstructiond
  com.apple.localizationswitcherd
  com.apple.managedassetsd
  com.apple.ManagedSettingsAgent
  com.apple.maps.destinationd
  com.apple.Maps.geocorrectiond
  com.apple.Maps.mapspushd
  com.apple.Maps.mapssyncd
  com.apple.mediaanalysisd
  com.apple.merchantd
  com.apple.mobiletimerd
  com.apple.modelcatalogd
  com.apple.nanoappregistryd
  com.apple.nanomapscd
  com.apple.nanonewscd
  com.apple.nanoregistrylaunchd
  com.apple.nanosystemsettingsd
  com.apple.navd
  com.apple.newsd
  com.apple.NPKCompanionAgent
  com.apple.pairedsyncd
  com.apple.pairedunlockd
  com.apple.parsec-fbf
  com.apple.passd
  com.apple.peopled
  com.apple.photoanalysisd
  com.apple.photos.ImageConversionService
  com.apple.photos.VideoConversionService
  com.apple.photosface
  com.apple.PosterBoard
  com.apple.rapportd
  com.apple.remindd
  com.apple.replicatord
  com.apple.revisiond
  com.apple.routined
  com.apple.Safari.passwordbreachd
  com.apple.SafariBookmarksSyncAgent
  com.apple.schooltimed
  com.apple.ScreenTimeAgent
  com.apple.ScreenTimeSettingsAgent
  com.apple.searchd
  com.apple.security.otpaird
  com.apple.sharingd
  com.apple.siri.acousticsignature
  com.apple.siri.context.service
  com.apple.siriactionsd
  com.apple.siriinferenced
  com.apple.siriknowledged
  com.apple.sirittsd
  com.apple.sociallayerd
  com.apple.speechmaintenanced
  com.apple.spotlightknowledged
  com.apple.spotlightknowledged.updater
  com.apple.suggestd
  com.apple.telephonyutilities.callservicesd
  com.apple.textunderstandingd
  com.apple.triald
  com.apple.tvremoted
  com.apple.UsageTrackingAgent
  com.apple.videosubscriptionsd
  com.apple.voicebankingd
  com.apple.wcd
  com.apple.weatherd
  com.apple.WebBookmarks.webbookmarksd
"
# Every device of that name: each iOS runtime has its own, and which one a name boots is simctl's choice.
devices="$(xcrun simctl list devices available -j | jq -r --arg n "$sim" '.devices[][] | select(.name == $n) | "\(.udid) \(.state)"')"
[[ -n "$devices" ]] || { echo "slim-sim.sh: no simulator named '$sim'" >&2; exit 1; }
while read -r udid state; do
  [[ "$state" == Shutdown ]] || { echo "slim-sim.sh: '$sim' ($udid) is $state, not Shutdown" >&2; exit 1; }
  store="/private/var/tmp/com.apple.CoreSimulator.SimDevice.$udid"
  mkdir -p "$store"
  [[ -f "$store/disabled.plist" ]] || plutil -create xml1 "$store/disabled.plist"
  for service in $services; do
    # A plutil key path splits at dots.
    plutil -replace "${service//./\\.}" -bool YES "$store/disabled.plist"
  done
done <<<"$devices"
