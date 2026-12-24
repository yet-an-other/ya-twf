import Toybox.Graphics;
import Toybox.Lang;

// Stateless foreground-only Tile registry routing append-only TileId 0..9 via switch (ADR-0003).
module TileRegistry {
    (:extendedCode)
    function fromNumber(value as Number) as TileId? {
        switch (value) {
            case 0:
                return TILE_EMPTY;
            case 1:
                return TILE_LOCATION;
            case 2:
                return TILE_WORLD_CLOCK;
            case 3:
                return TILE_BODY_BATTERY;
            case 4:
                return TILE_STRESS;
            case 5:
                return TILE_WEATHER;
            case 6:
                return TILE_HEART_RATE;
            case 7:
                return TILE_STEPS;
            case 8:
                return TILE_FX;
            case 9:
                return TILE_SUN_EVENT;
            default:
                return null;
        }
    }

    (:extendedCode)
    function getSupportedArchetypes(tileId as TileId) as Number {
        switch (tileId) {
            case TILE_EMPTY:
            case TILE_BODY_BATTERY:
            case TILE_STRESS:
            case TILE_STEPS:
            case TILE_SUN_EVENT:
                return SlotLayout.ARCH_ALL;
            case TILE_LOCATION:
            case TILE_FX:
                return SlotLayout.ARCH_BANNER | SlotLayout.ARCH_WIDE_CARD;
            case TILE_WORLD_CLOCK:
                return SlotLayout.ARCH_BANNER | SlotLayout.ARCH_WIDE_CARD | SlotLayout.ARCH_CIRCULAR_DIAL;
            case TILE_WEATHER:
            case TILE_HEART_RATE:
                return SlotLayout.ARCH_BANNER | SlotLayout.ARCH_COMPACT_METRIC | SlotLayout.ARCH_WIDE_CARD | SlotLayout.ARCH_CIRCULAR_DIAL;
            default:
                return 0;
        }
    }

    (:extendedCode)
    function getFeedMask(tileId as TileId, archetype as Number) as Number {
        switch (tileId) {
            case TILE_EMPTY:
                return DataFeeds.FEED_NONE;
            case TILE_LOCATION:
                return DataFeeds.FEED_WC_LOCATION;
            case TILE_WORLD_CLOCK:
                return DataFeeds.FEED_WORLD_CLOCK;
            case TILE_BODY_BATTERY:
                return DataFeeds.FEED_BODY_BATTERY;
            case TILE_STRESS:
                return DataFeeds.FEED_STRESS_HISTORY;
            case TILE_WEATHER:
                return DataFeeds.FEED_WC_WEATHER | DataFeeds.FEED_DEVICE_WEATHER;
            case TILE_HEART_RATE:
                return DataFeeds.FEED_HEART_RATE;
            case TILE_STEPS:
                return DataFeeds.FEED_ACTIVITY_METRICS;
            case TILE_FX:
                return DataFeeds.FEED_WC_FX;
            case TILE_SUN_EVENT:
                return DataFeeds.FEED_SUN_EVENTS;
            default:
                return DataFeeds.FEED_NONE;
        }
    }

    function getComplicationTypes(tileId as TileId, archetype as Number) as Array<Number> {
        return [] as Array<Number>;
    }

    (:extendedCode)
    function getSlotIconIds(tileId as TileId, slot as SlotDef) as Array<Lang.ResourceId> {
        switch (tileId) {
            case TILE_BODY_BATTERY:
                return [Rez.Drawables.IcBodyBattery] as Array<Lang.ResourceId>;
            case TILE_STRESS:
                return [Rez.Drawables.IcStress] as Array<Lang.ResourceId>;
            case TILE_HEART_RATE:
                return [Rez.Drawables.IcHeartRate] as Array<Lang.ResourceId>;
            case TILE_STEPS:
                return [Rez.Drawables.IcSteps] as Array<Lang.ResourceId>;
            case TILE_WEATHER:
                return _weatherIcons(slot);
            case TILE_FX:
                return FxTile.usesExchangeIcon(slot)
                    ? ([Rez.Drawables.IcExchange] as Array<Lang.ResourceId>)
                    : ([] as Array<Lang.ResourceId>);
            case TILE_SUN_EVENT:
                return [Rez.Drawables.IcSunrise, Rez.Drawables.IcSunset] as Array<Lang.ResourceId>;
            default:
                return [] as Array<Lang.ResourceId>;
        }
    }

    (:extendedCode)
    function computeFeedMask(bindings as Array<TileId>, slots as Array<SlotDef>) as Number {
        var mask = DataFeeds.FEED_NONE;
        var count = bindings.size();
        if (slots.size() < count) {
            count = slots.size();
        }
        for (var i = 0; i < count; i++) {
            var tileId = bindings[i];
            if (tileId != TILE_EMPTY) {
                mask |= getFeedMask(tileId, slots[i].archetype);
            }
        }
        return mask;
    }

    (:extendedCode)
    function _weatherIcons(slot as SlotDef) as Array<Lang.ResourceId> {
        var ids = slot.slotIndex == SlotLayout.SLOT_CARD_TOP ? [
            Rez.Drawables.IcWxLgClearDay, Rez.Drawables.IcWxLgClearNight,
            Rez.Drawables.IcWxLgCloudy, Rez.Drawables.IcWxLgFog,
            Rez.Drawables.IcWxLgPartlyCloudyDay, Rez.Drawables.IcWxLgPartlyCloudyNight,
            Rez.Drawables.IcWxLgRain, Rez.Drawables.IcWxLgSnow,
            Rez.Drawables.IcWxLgSleet, Rez.Drawables.IcWxLgWind,
        ] as Array<Lang.ResourceId> : [
            Rez.Drawables.IcWxClearDay, Rez.Drawables.IcWxClearNight,
            Rez.Drawables.IcWxCloudy, Rez.Drawables.IcWxFog,
            Rez.Drawables.IcWxPartlyCloudyDay, Rez.Drawables.IcWxPartlyCloudyNight,
            Rez.Drawables.IcWxRain, Rez.Drawables.IcWxSnow,
            Rez.Drawables.IcWxSleet, Rez.Drawables.IcWxWind,
        ] as Array<Lang.ResourceId>;
        var wide = slot.archetype == SlotLayout.ARCH_WIDE_CARD;
        if (wide) {
            ids.add(Rez.Drawables.IcTemp);
            ids.add(Rez.Drawables.IcTempOutline);
            ids.add(Rez.Drawables.IcWind);
        }
        if (wide || WeatherTile.usesCompactRow(slot)) {
            ids.add(Rez.Drawables.IcPrecip);
        }
        return ids;
    }

    (:extendedCode)
    function collectActiveIconIds(bindings as Array<TileId>, slots as Array<SlotDef>) as Array<Lang.ResourceId> {
        var active = [] as Array<Lang.ResourceId>;
        var count = bindings.size();
        if (slots.size() < count) {
            count = slots.size();
        }
        for (var i = 0; i < count; i++) {
            var tileId = bindings[i];
            if (tileId == TILE_EMPTY) {
                continue;
            }
            var ids = getSlotIconIds(tileId, slots[i]);
            for (var j = 0; j < ids.size(); j++) {
                var resId = ids[j];
                if (active.indexOf(resId) == -1) {
                    active.add(resId);
                }
            }
        }
        return active;
    }

    // Country changes arrive between rebinds. Resolve once, never on the draw path.
    (:extendedCode)
    function syncIcons(bindings as Array<TileId>, slots as Array<SlotDef>, ctx as DrawContext, bindingsChanged as Boolean) as Void {
        var loc = ctx.data.location;
        var country = (bindings.indexOf(TILE_LOCATION) != -1 && SlotRenderers.isLiveState(loc.state))
            ? loc.countryCode : null;
        var changed = (country == null) ? ctx.flagCountry != null : !country.equals(ctx.flagCountry);
        if (changed) {
            ctx.flagCountry = country;
            ctx.locationFlagId = (country != null) ? CountryFlags.resolve(country) : null;
        }
        if (bindingsChanged || changed) {
            var ids = collectActiveIconIds(bindings, slots);
            if (ctx.locationFlagId != null) {
                ids.add(ctx.locationFlagId as Lang.ResourceId);
            }
            ctx.icons.sync(ids);
        }
    }

    function fillTileReading(
        tileId as TileId,
        reading as TileReading,
        slot as SlotDef,
        ctx as DrawContext
    ) as Void {
        reading.reset();
        switch (tileId) {
            case TILE_LOCATION:
                LocationTile.fillReading(reading, slot, ctx);
                break;
            case TILE_WORLD_CLOCK:
                WorldClockTile.fillReading(reading, slot, ctx);
                break;
            case TILE_BODY_BATTERY:
                BodyBatteryTile.fillReading(reading, slot, ctx);
                break;
            case TILE_STRESS:
                StressTile.fillReading(reading, slot, ctx);
                break;
            case TILE_WEATHER:
                WeatherTile.fillReading(reading, slot, ctx);
                break;
            case TILE_HEART_RATE:
                HeartRateTile.fillReading(reading, slot, ctx);
                break;
            case TILE_STEPS:
                StepsTile.fillReading(reading, slot, ctx);
                break;
            case TILE_FX:
                FxTile.fillReading(reading, slot, ctx);
                break;
            case TILE_SUN_EVENT:
                SunEventTile.fillReading(reading, slot, ctx);
                break;
            default:
                break;
        }
    }

    function drawSlot(tileId as TileId, dc as Dc, slot as SlotDef, ctx as DrawContext) as Void {
        switch (tileId) {
            case TILE_EMPTY:
                return;
            case TILE_WEATHER:
                ctx.reading.reset();
                WeatherTile.draw(dc, slot, ctx);
                return;
            case TILE_FX:
                ctx.reading.reset();
                FxTile.draw(dc, slot, ctx);
                return;
            default:
                fillTileReading(tileId, ctx.reading, slot, ctx);
                SlotRenderers.render(dc, slot, ctx.reading, ctx);
                return;
        }
    }
}
