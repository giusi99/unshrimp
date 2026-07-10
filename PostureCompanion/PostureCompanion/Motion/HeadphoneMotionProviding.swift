import Foundation

protocol HeadphoneMotionProviding: AnyObject {
    var onSample: ((HeadphoneOrientationSample) -> Void)? { get set }
    var onStatusChange: ((HeadphoneMotionStatus) -> Void)? { get set }
    var onConnectionChange: ((HeadphoneConnectionState) -> Void)? { get set }

    var status: HeadphoneMotionStatus { get }
    var connectionState: HeadphoneConnectionState { get }
    var isMonitoring: Bool { get }

    func refreshStatus()
    func startMonitoring()
    func stopMonitoring()
}
