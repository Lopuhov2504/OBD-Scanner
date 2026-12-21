/// Correlate a single decoded response with the request, without authorizing transmission.
public enum ServiceReplyCheck {
    public static func probe(_ replies: [[UInt8]]) -> Bool {
        replies == [[0x7E, 0x00]]
    }

    public static func matches(_ request: [UInt8], _ reply: [UInt8]) -> Bool {
        guard let service = request.first, reply.first == service &+ 0x40 else { return false }
        switch service {
        case 0x22:
            return request.count == 3 && reply.count > 3 &&
                reply[1] == request[1] && reply[2] == request[2]
        case 0x10:
            return request.count == 2 && reply.count >= 2 && reply[1] == request[1]
        case 0x2E:
            return request.count > 3 && reply.count == 3 &&
                reply[1] == request[1] && reply[2] == request[2]
        case 0x31:
            return request.count >= 4 && reply.count >= 4 && reply[1...3] == request[1...3]
        default: return false
        }
    }
}
