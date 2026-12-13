import regex

schema CronSchedule:
    """Deprecated helper, kept for compatibility; ComponentTask validates its schedule itself.

    Attributes
    ----------
    schedule : str, required
        Cron expression.
    """
    schedule: str

    check:
        regex.match( schedule, "(((\d+,)+\d+|(\d+(\/|-)\d+)|\d+|\*) ?){1,5}" )
