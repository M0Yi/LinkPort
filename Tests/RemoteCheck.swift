// SPDX-License-Identifier: AGPL-3.0-only
import Foundation
@main struct RemoteCheck {
 @MainActor static func main() async throws {
 let pair=readLine()!
 var fields=pair.components(separatedBy:":")
 let client=Remote()
 client.host="127.0.0.1"
 func waitForReply()async throws {
 for _ in 0..<300{
 if !client.waiting && client.state?.Busy != true{return}
 try await Task.sleep(nanoseconds:50_000_000)
 }
 fatalError("test timeout")
 }
 fields[1]=String(repeating:"0",count:64)
 client.pair=fields.joined(separator:":");client.connect()
 try await waitForReply()
 precondition(client.state==nil)
 client.pair=pair;client.connect();try await waitForReply()
 precondition(client.state?.Authorized==false,client.note)
 client.request("login");try await waitForReply()
 for p in ["LPPHONE","LPCODE","LPPASS"]{
 precondition(client.state?.Prompt==p,client.note)
 client.request("answer","mock");try await waitForReply()
 }
 precondition(client.state?.Running==true,client.note)
 client.request("add","https://t.me/test/123");try await waitForReply()
 let id=client.state!.Tasks.first!.id
 precondition(client.copied==id)
 client.disconnect()
 client.pair=pair;client.connect();try await waitForReply()
 precondition(client.state?.Tasks.first?.Live==true)
 client.request("stop");try await waitForReply()
 precondition(client.state?.Authorized==true && client.state?.Running==false)
 client.request("start");try await waitForReply()
 precondition(client.state?.Tasks.first?.id==id && client.state?.Tasks.first?.Live==true)
 client.request("remove",id);try await waitForReply()
 precondition(client.state?.Tasks.count==0)
 client.request("stop");try await waitForReply()
 client.disconnect()
 print("TLS pin rejection, pairing, auth prompts, add, disconnect, stop, restart and remove passed")
 }
}
