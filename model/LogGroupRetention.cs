using System;

namespace Worker369.AWS;

public enum RetentionDays
{
    OneDay         = 1,
    ThreeDays      = 3,
    FiveDays       = 5,
    OneWeek        = 7,
    TwoWeeks       = 14,
    OneMonth       = 30,
    TwoMonths      = 60,
    ThreeMonths    = 90,
    FourMonths     = 120,
    FiveMonths     = 150,
    SixMonths      = 180,
    OneYear        = 365,
    ThirteenMonths = 400,
    EighteenMonths = 545,
    TwoYears       = 731,
    ThreeYears     = 1096,
    FiveYears      = 1827,
    SevenYears     = 2557,
    TenYears       = 3653
}

public sealed class LogGroupRetention : IComparable, IComparable<LogGroupRetention>
{
    public static readonly LogGroupRetention _NeverExpire = new(int.MaxValue, "NeverExpire", "∞");

    public static readonly LogGroupRetention _1Day = new(1, "OneDay", "1 Day");

    public static readonly LogGroupRetention _3Days = new(3, "ThreeDays", "3 Days");

    public static readonly LogGroupRetention _5Days = new(5, "FiveDays", "5 Days");

    public static readonly LogGroupRetention _1Week = new(7, "OneWeek", "1 Week");

    public static readonly LogGroupRetention _2Weeks = new(14, "TwoWeeks", "2 Weeks");

    public static readonly LogGroupRetention _1Month = new(30, "OneMonth", "1 Month");

    public static readonly LogGroupRetention _2Months = new(60, "TwoMonths", "2 Months");

    public static readonly LogGroupRetention _3Months = new(90, "ThreeMonths", "3 Months");

    public static readonly LogGroupRetention _4Months = new(120, "FourMonths", "4 Months");

    public static readonly LogGroupRetention _5Months = new(150, "FiveMonths", "5 Months");

    public static readonly LogGroupRetention _6Months = new(180, "SixMonths", "6 Months");

    public static readonly LogGroupRetention _1Year = new(365, "OneYear", "1 Year");

    public static readonly LogGroupRetention _13Months = new(400, "ThirteenMonths", "400 Days");

    public static readonly LogGroupRetention _18Months = new(545, "EighteenMonths", "545 Days");

    public static readonly LogGroupRetention _2Years = new(731, "TwoYears", "2 Years");

    public static readonly LogGroupRetention _3Years = new(1096, "ThreeYears", "3 Years");

    public static readonly LogGroupRetention _5Years = new(1827, "FiveYears", "5 Years");

    public static readonly LogGroupRetention _7Years = new(2557, "SevenYears", "7 Years");

    public static readonly LogGroupRetention _10Years = new(3653, "TenYears", "10 Years");

    public int Days { get; }
    public string Name { get; }
    public string Description { get; }

    private LogGroupRetention(int days, string name, string description)
    {
        Days = days;
        Name = name;
        Description = description;
    }

    public static LogGroupRetention FindValue(int days)
    {
        return days switch
        {
            3 => _3Days,
            5 => _5Days,
            7 => _1Week,
            14 => _2Weeks,
            30 => _1Month,
            60 => _2Months,
            90 => _3Months,
            120 => _4Months,
            150 => _5Months,
            180 => _6Months,
            365 => _1Year,
            400 => _13Months,
            545 => _18Months,
            731 => _2Years,
            1096 => _3Years,
            1827 => _5Years,
            2557 => _7Years,
            3653 => _10Years,
            _ => _NeverExpire,
        };
    }
    public int CompareTo(object obj)
    {
        if (obj is null) return 1;

        return obj is LogGroupRetention other
            ? Days.CompareTo(other.Days)
            : throw new ArgumentException("Object is not a LogGroupRetention");
    }

    public int CompareTo(LogGroupRetention other)
    {
        if (other is null)
            return 1;

        return Days.CompareTo(other.Days);
    }

    public override string ToString() => Description;

    public override bool Equals(object obj)
    {
        return obj is LogGroupRetention other
            && Days == other.Days;
    }

    public override int GetHashCode() => Days;
}
