enum AnalyticsRecordType: String {
    case event
    case set = "user_property_set"
    case unset = "user_property_unset"
    case identify
    case reset
}
