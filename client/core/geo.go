package core

import (
	"github.com/metacubex/mihomo/component/geodata"
	"github.com/metacubex/mihomo/component/updater"
	"github.com/metacubex/mihomo/config"
)

var errGeoUpdateUnsupported = &MethodError{
	Code:    "not_implemented",
	Message: "geo database updates are not supported",
}

var stopGeoUpdater = updater.StopGeoUpdater

func init() {
	disableGeoDownloads()
}

func disableGeoDownloads() {
	updater.SetGeoAutoUpdate(false)
	geodata.SetGeoIpUrl("")
	geodata.SetMmdbUrl("")
	geodata.SetGeoSiteUrl("")
	geodata.SetASNUrl("")
}

func stripGeoConfig(raw *config.RawConfig) {
	raw.GeoAutoUpdate = false
	raw.GeoXUrl = config.RawGeoXUrl{}
}

func setGeoResourceUrl(string, string) {}

func handleUpdateGeoData(GeoUpdateParams) error {
	return errGeoUpdateUnsupported
}

func syncGeoUpdater(*bool, *int) {
	reconcileGeoUpdater()
}

func reconcileGeoUpdater() {
	disableGeoDownloads()
	stopGeoUpdater()
}
