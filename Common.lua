local _, StatsLog = ...

StatsLog.AddOnColor = CreateColorFromRGBHexString("00FF98") -- Retail Monk color

function StatsLog:PrintMessage(...)
    print(self.AddOnColor:WrapTextInColorCode"Stats Log:", ...)
end