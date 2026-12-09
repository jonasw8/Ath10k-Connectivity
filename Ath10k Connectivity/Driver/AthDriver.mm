#import <Cocoa/Cocoa.h>
#import <IOKit/IOKitLib.h>
#import <CommonCrypto/CommonHMAC.h>
#import <CommonCrypto/CommonCryptor.h>
#import <CommonCrypto/CommonKeyDerivation.h>
#import <Security/Security.h>
#include "Ath10kControl.hpp"
#include "ScanFreshness.hpp"
#include "PollingPolicy.hpp"
#include "Ath10kSupplicant.hpp"
#import "AthDriver.h"
#import "AthLocalization.h"
struct MacCrypto {
 static bool hmac(const uint8_t *k,size_t kl,const uint8_t *p,size_t n,uint8_t *out){CCHmac(kCCHmacAlgSHA1,k,kl,p,n,out);return true;}
 static bool decrypt(const uint8_t *key,const uint8_t *in,uint8_t *out){size_t done=0;return CCCrypt(kCCDecrypt,kCCAlgorithmAES,kCCOptionECBMode,key,16,nullptr,in,16,out,16,&done)==kCCSuccess && done==16;}
 static bool random(uint8_t *p,size_t n){return SecRandomCopyBytes(kSecRandomDefault,n,p)==errSecSuccess;}
};
static uint32_t read32(const uint8_t *p){return uint32_t(p[0])|uint32_t(p[1])<<8|uint32_t(p[2])<<16|uint32_t(p[3])<<24;}
static NSString *macString(const uint8_t *b){return [NSString stringWithFormat:@"%02x:%02x:%02x:%02x:%02x:%02x",b[0],b[1],b[2],b[3],b[4],b[5]];}
@interface AthDriver () {
 AthApp::ScanFreshness _scanFreshness;
 NSMutableArray<NSData *> *_rows;
 NSTimer *_timer;
 io_connect_t _driver;
 io_service_t _service;
 AthSecurity::Supplicant<MacCrypto> _supplicant;
 uint8_t _pending[160], _pendingKeys[39], _radioPeer[6]; size_t _pendingLength;
 uint32_t _keyOperation, _waitPhase, _generation;
 BOOL _session,_secure,_authorized,_m4Sent,_failed,_disconnecting,_held,_sleeping,_loaded,_running;
 CFTimeInterval _openedAt,_connectedAt,_candidateAt,_jobAt,_retryAt,_lastRecovery,_recoveryWindow,_lastDiagnostics;
 CFTimeInterval _fastPollUntil;
 NSUInteger _recoveryAttempts;
 NSString *_failureMessage,*_radioDiagnostics,*_radioDiagnosticsBSSID;
}
- (void)updatePollingTimer;
- (void)requestFastPolling;
- (void)tick:(NSTimer *)timer;
- (void)pollDriver;
@end
@implementation AthDriver
-(instancetype)init {
 if((self=[super init])){self.status=AthL(@"Procurando a kext…");self.password=@"";self.hiddenSSID=@"";self.diagnostics=AthL(@"Sem comunicação com o driver.");self.networks=@[];self.selectedIndex=-1;self.editingEnabled=YES;self.interfaceName=@"";self.connectedSSID=@"";self.connectedBSSID=@"";self.driverVersion=@"";self.connectionPHY=@"";self.signalDbm=INT32_MIN;_rows=[NSMutableArray array];}return self;
}
-(BOOL)sessionActive{return _session;}
-(BOOL)sessionFailed{return _failed;}
-(kern_return_t)call:(uint32_t)op request:(AthControl::Request *)input response:(AthControl::Response *)output {
 if(!_driver)return kIOReturnNotOpen;
 AthControl::Request empty{};if(!input)input=&empty;input->operation=op;
 AthControl::Response temporary{};if(!output)output=&temporary;
 size_t size=sizeof(*output);kern_return_t r=IOConnectCallStructMethod(_driver,0,input,sizeof(*input),output,&size);
 if(r==KERN_SUCCESS && (size!=sizeof(*output)||output->version!=AthControl::version||output->length>sizeof(output->data)))return kIOReturnBadMessageID;
 output->error[sizeof(output->error)-1]=0;return r;
}
-(void)clearSession {
 _supplicant.reset();AthSecurity::wipe(_pending,sizeof(_pending));AthSecurity::wipe(_pendingKeys,sizeof(_pendingKeys));
 _pendingLength=0;_keyOperation=0;_jobAt=0;_waitPhase=0;_held=NO;_session=NO;_secure=NO;_authorized=NO;_m4Sent=NO;_disconnecting=NO;_candidateAt=0;self.password=@"";
}
-(void)closeDriver {
 [self clearSession];if(_driver){IOServiceClose(_driver);_driver=0;}if(_service){IOObjectRelease(_service);_service=0;}
 self.available=NO;self.linkUp=NO;self.scanning=NO;self.canConnect=NO;self.canDisconnect=NO;self.canCancel=NO;self.editingEnabled=YES;
 self.interfaceName=@"";self.connectionPHY=@"";memset(_radioPeer,0,sizeof(_radioPeer));_loaded=NO;_scanFreshness={};self.scanSucceeded=NO;_retryAt=CFAbsoluteTimeGetCurrent()+2;_radioDiagnostics=nil;_radioDiagnosticsBSSID=nil;_lastDiagnostics=0;
}
-(void)start {
 _running=YES;
 [self openDriver];
 [self requestFastPolling];
}
-(void)updatePollingTimer {
 AthApp::DriverPollingState state{};
 state.running=_running;state.sleeping=_sleeping;state.driverOpen=_driver!=0;
 state.urgent=[NSProcessInfo processInfo].systemUptime<_fastPollUntil;state.scanning=self.scanning;
 state.session=_session;state.secure=_secure;state.linkUp=self.linkUp;state.authorized=_authorized;
 state.disconnecting=_disconnecting;
 state.securityBusy=_pendingLength || _keyOperation || _waitPhase || _held || _jobAt || _supplicant.pairwisePending();
 NSTimeInterval interval=AthApp::driverPollingInterval(state);
 if(interval==0){[_timer invalidate];_timer=nil;return;}
 if(_timer && _timer.timeInterval==interval)return;
 [_timer invalidate];
 _timer=[NSTimer timerWithTimeInterval:interval target:self selector:@selector(tick:) userInfo:nil repeats:YES];
 _timer.tolerance=AthApp::driverPollingTolerance(interval);
 [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}
-(void)requestFastPolling {
 _fastPollUntil=[NSProcessInfo processInfo].systemUptime+1;
 [self updatePollingTimer];
}
-(void)openDriver {
 if(_driver||_sleeping)return;
 _service=IOServiceGetMatchingService(kIOMasterPortDefault,IOServiceMatching("Ath10kPCIDevice"));
 if(!_service){self.status=AthL(@"Aguardando Ath10kMac. As redes aparecerão quando a kext estiver disponível.");_retryAt=CFAbsoluteTimeGetCurrent()+2;return;}
 kern_return_t r=IOServiceOpen(_service,mach_task_self(),AthControl::clientType,&_driver);
 if(r){IOObjectRelease(_service);_service=0;_driver=0;self.status=[NSString stringWithFormat:AthL(@"Não foi possível abrir a kext (0x%x). Confira a versão e se outro app mantém a sessão."),r];_retryAt=CFAbsoluteTimeGetCurrent()+2;return;}
 self.available=YES;_openedAt=CFAbsoluteTimeGetCurrent();[self findInterface];[self requestFastPolling];
}
-(void)findInterface {
 if(!_service)return;io_iterator_t iterator=0;
 if(IORegistryEntryCreateIterator(_service,kIOServicePlane,kIORegistryIterateRecursively,&iterator))return;
 io_registry_entry_t child;while((child=IOIteratorNext(iterator))){
  if(IOObjectConformsTo(child,"IOEthernetInterface")){
   CFTypeRef name=IORegistryEntryCreateCFProperty(child,CFSTR("IOBSDName"),kCFAllocatorDefault,0);
   if(name && CFGetTypeID(name)==CFStringGetTypeID())self.interfaceName=[(__bridge NSString *)name copy];
   if(name)CFRelease(name);
  }IOObjectRelease(child);
 }IOObjectRelease(iterator);
}
-(void)loadRows:(AthControl::Response const&)st {
 NSString *selectedBSSID=self.selectedIndex>=0 && (NSUInteger)self.selectedIndex<self.networks.count?self.networks[(NSUInteger)self.selectedIndex][@"bssid"]:nil;
 [_rows removeAllObjects];NSMutableArray *items=[NSMutableArray array];
 for(uint32_t i=0;i<st.count && i<256;++i){AthControl::Request q{};AthControl::Response r{};q.index=i;
  if([self call:AthControl::BSS request:&q response:&r]||r.length<44||r.data[0]>32)continue;
  uint16_t rsn=AthSecurity::le16(r.data+42);if(rsn>r.length-44)continue;
  [_rows addObject:[NSData dataWithBytes:r.data length:r.length]];
  NSString *ssid=[[NSString alloc] initWithBytes:r.data+8 length:r.data[0] encoding:NSUTF8StringEncoding];if(!ssid.length)ssid=r.data[0]?AthL(@"SSID binário"):AthL(@"Rede oculta");
  NSInteger signal=INT32_MIN;if(r.length>=48u+rsn){uint32_t snr=read32(r.data+44+rsn);if(snr<=95)signal=(NSInteger)snr-95;}
  BOOL hidden=r.data[0]==0 || (r.length>=52u+rsn && (read32(r.data+48+rsn)&2));
  if(hidden)ssid=AthL(@"Rede oculta");
  [items addObject:@{@"credentialID":[[NSData dataWithBytes:r.data+8 length:r.data[0]] base64EncodedStringWithOptions:0],@"ssid":ssid,@"bssid":macString(r.data+2),@"channel":@(r.data[40]),@"signal":@(signal),@"security":r.data[1]?(r.data[41]?@"WPA2 AES":AthL(@"Segurança não suportada")):AthL(@"Aberta"),@"secure":@(r.data[1]!=0),@"supported":@((!r.data[1]||r.data[41]) && (!(r.data[40]>=52 && r.data[40]<=144)||self.stationDFSAvailable)),@"hidden":@(hidden),@"index":@(_rows.count-1)}];
 }
 self.networks=items;self.selectedIndex=-1;for(NSUInteger i=0;i<items.count;++i)if([items[i][@"bssid"] isEqual:selectedBSSID])self.selectedIndex=i;
 if(self.selectedIndex<0 && items.count)self.selectedIndex=0;_loaded=YES;
}
-(BOOL)refresh {
 if(!_driver)return NO;
 [self requestFastPolling];
 if(!self.extensionsAvailable){AthControl::Response st{};if(![self call:AthControl::Status request:nullptr response:&st] && (st.flags&2))[self loadRows:st];self.status=AthL(@"Esta kext oferece somente o cache inicial. Scan novo requer Ath10kMac 0.0.73.");return NO;}
 if(self.scanning){AthControl::Request q{};q.index=1;[self call:AthControl::Scan request:&q response:nullptr];return NO;}
 kern_return_t r=[self call:AthControl::Scan request:nullptr response:nullptr];
 if(!r){_scanFreshness.accepted();self.scanSucceeded=NO;self.canConnect=NO;self.scanning=YES;self.status=AthL(@"Pesquisando redes nos canais habilitados pelo driver…");}
 else self.status=[NSString stringWithFormat:AthL(@"Scan indisponível no momento (0x%x). Aguarde a associação ou a negociação de chaves."),r];
 return r==KERN_SUCCESS;
}
-(void)connect {
 if(!self.canConnect||self.selectedIndex<0||(NSUInteger)self.selectedIndex>=_rows.count)return;
 [self requestFastPolling];
 NSMutableData *row=[_rows[(NSUInteger)self.selectedIndex] mutableCopy];uint8_t *b=(uint8_t *)row.mutableBytes;
 uint16_t rsn=AthSecurity::le16(b+42);BOOL hidden=!b[0] || (row.length>=52u+rsn && (read32(b+48+rsn)&2));
 NSString *selectedSSID=self.networks[(NSUInteger)self.selectedIndex][@"ssid"];
 if(hidden){
  NSData *name=[self.hiddenSSID dataUsingEncoding:NSUTF8StringEncoding];
  if(!self.hiddenSSIDAvailable || !name.length || name.length>32){self.status=AthL(@"Informe o SSID oculto (1 a 32 bytes UTF-8). Requer kext 0.0.82.");return;}
  b[0]=(uint8_t)name.length;memset(b+8,0,32);memcpy(b+8,name.bytes,name.length);selectedSSID=self.hiddenSSID;
 }
 if(b[40]>=52 && b[40]<=144 && !self.stationDFSAvailable){self.status=AthL(@"Conexão DFS ainda não habilitada. Use canais 1–13, 36–48 ou 149–165.");return;}
 if(!b[0] || (b[1]&&!b[41])){self.status=AthL(@"Esta rede exige uma segurança ainda não suportada ou não informa o SSID.");return;}
 AthControl::Response st{};if([self call:AthControl::Status request:nullptr response:&st])return;
 _secure=b[1];if(_secure){NSData *password=[self.password dataUsingEncoding:NSUTF8StringEncoding];uint8_t pmk[32]{},nonce[32]{};
  bool ok=password.length>=8 && password.length<=63 && CCKeyDerivationPBKDF(kCCPBKDF2,(const char *)password.bytes,password.length,b+8,b[0],kCCPRFHmacAlgSHA1,4096,pmk,32)==kCCSuccess && MacCrypto::random(nonce,32) && _supplicant.begin(pmk,nonce,st.local,b+2,b+44,AthSecurity::le16(b+42));
  AthSecurity::wipe(pmk,32);AthSecurity::wipe(nonce,32);self.password=@"";
  if(!ok){_supplicant.reset();self.status=AthL(@"Confira a senha WPA2: 8 a 63 bytes. Não foi possível iniciar a negociação.");return;}
 }
 AthControl::Request q{};q.index=hidden?1:0;q.length=8+b[0];memcpy(q.data,b,q.length);kern_return_t r=[self call:AthControl::Connect request:&q response:nullptr];
 if(r){_supplicant.reset();self.status=[NSString stringWithFormat:AthL(@"Não iniciou a conexão (0x%x). Verifique o diagnóstico e se a interface está habilitada."),r];return;}
 _session=YES;_failed=NO;_failureMessage=nil;_connectedAt=CFAbsoluteTimeGetCurrent();_authorized=NO;_m4Sent=NO;
 self.connectedSSID=selectedSSID;self.connectedBSSID=macString(b+2);
 self.canConnect=NO;self.editingEnabled=NO;self.status=AthL(@"Associando à rede…");
}
-(void)fail:(NSString *)message {
 _failed=YES;_failureMessage=[message copy];self.status=message;
 if(_session && self.extensionsAvailable){[self cancel];self.status=message;}
 else if(_session){[self call:AthControl::Abort request:nullptr response:nullptr];[self clearSession];}
}
-(void)cancel {
 if(!_session||_disconnecting)return;
 [self requestFastPolling];
 kern_return_t r=[self call:self.extensionsAvailable?AthControl::Cancel:AthControl::Disconnect request:nullptr response:nullptr];
 if(r){self.status=[NSString stringWithFormat:AthL(@"Não foi possível cancelar (0x%x)."),r];return;}
 _disconnecting=YES;_supplicant.reset();AthSecurity::wipe(_pending,sizeof(_pending));AthSecurity::wipe(_pendingKeys,sizeof(_pendingKeys));_pendingLength=0;_keyOperation=0;self.status=AthL(@"Cancelando e liberando a sessão no firmware…");
}
-(void)disconnect {
 if(_disconnecting || !_session)return;
 [self requestFastPolling];
 if(!self.canDisconnect){[self cancel];return;}
 kern_return_t r=[self call:AthControl::Disconnect request:nullptr response:nullptr];
 if(r){self.status=[NSString stringWithFormat:AthL(@"Não foi possível desconectar (0x%x)."),r];return;}
 _disconnecting=YES;_supplicant.reset();AthSecurity::wipe(_pending,sizeof(_pending));AthSecurity::wipe(_pendingKeys,sizeof(_pendingKeys));_pendingLength=0;_keyOperation=0;self.status=AthL(@"Desconectando…");
}
-(BOOL)disconnectForRoaming {
 if(!self.canDisconnect || self.scanning || _held || _pendingLength || _keyOperation || _supplicant.pairwisePending())return NO;
 [self disconnect];return _disconnecting;
}
-(void)recover {
 if(!_driver){_retryAt=0;[self openDriver];return;}
 if(!self.extensionsAvailable){self.status=AthL(@"Recuperação pelo app requer Ath10kMac 0.0.73.");return;}
 CFTimeInterval now=CFAbsoluteTimeGetCurrent();if(now-_lastRecovery<20)return;
 if(now-_recoveryWindow>300){_recoveryWindow=now;_recoveryAttempts=0;}
 if(_recoveryAttempts>=3){self.status=AthL(@"Recuperação pausada após três tentativas. Consulte o diagnóstico e reinicie o computador se necessário.");return;}
 [self requestFastPolling];
 _lastRecovery=now;
 kern_return_t r=[self call:AthControl::Restart request:nullptr response:nullptr];
 if(!r){_lastRecovery=now;++_recoveryAttempts;[self closeDriver];self.status=AthL(@"Recuperando o driver; aguardando a nova interface…");}
 else self.status=[NSString stringWithFormat:AthL(@"Recuperação recusada (0x%x): suspensão, outra sessão ou DMA não liberado. Consulte o diagnóstico."),r];
}
-(void)suspend {_sleeping=YES;[self updatePollingTimer];}
-(void)resume {_sleeping=NO;_retryAt=0;[self requestFastPolling];[self tick:nil];}
-(void)loadRadioDiagnostics:(CFTimeInterval)now {
 NSString *identity=self.linkUp?self.connectedBSSID:@"";
 const BOOL changed=![_radioDiagnosticsBSSID isEqualToString:identity];
 if(!_service || (!changed && now-_lastDiagnostics<5 && _radioDiagnostics))return;
 _radioDiagnosticsBSSID=[identity copy];
 _lastDiagnostics=now;CFMutableDictionaryRef properties=nullptr;
 if(IORegistryEntryCreateCFProperties(_service,&properties,kCFAllocatorDefault,0) || !properties){self.connectionPHY=@"";_radioDiagnostics=@"";return;}
 NSDictionary *values=(__bridge_transfer NSDictionary *)properties;
 id phy=values[@"Ath10kConnectionPHY"];
 self.connectionPHY=self.linkUp && [phy isKindOfClass:NSString.class] && [phy length]<=24?phy:@"";
 NSNumber *(^number)(NSString *)=^NSNumber *(NSString *key){id value=values[key];return [value isKindOfClass:NSNumber.class]?value:nil;};
 if(!number(@"Ath10kQoSEnabled")){_radioDiagnostics=@"";return;}
 NSMutableString *text=[NSMutableString stringWithFormat:AthL(@"\nQoS %@ · EDCA contador %@ · atualizações %@\nTX BE/BK/VI/VO %@/%@/%@/%@ · admissão descartada %@"),
  number(@"Ath10kQoSEnabled").boolValue?AthL(@"ativo"):AthL(@"legado"),number(@"Ath10kWMMParameterCount"),number(@"Ath10kAPMaintenanceCompleted"),
  number(@"Ath10kTXACBE"),number(@"Ath10kTXACBK"),number(@"Ath10kTXACVI"),number(@"Ath10kTXACVO"),number(@"Ath10kTXAdmissionDropped")];
 NSNumber *rateAge=number(@"Ath10kLinkRateAgeMs"),*noiseAge=number(@"Ath10kLinkNoiseAgeMs");
 if(self.linkUp && number(@"Ath10kLinkRateValid").boolValue && rateAge && rateAge.unsignedLongLongValue<=30000)
  [text appendFormat:AthL(@"\nTaxa amostrada TX %.1f / RX %.1f Mb/s · idade %.1f s"),number(@"Ath10kLinkTXRateKbps").doubleValue/1000,number(@"Ath10kLinkRXRateKbps").doubleValue/1000,rateAge.doubleValue/1000];
 else [text appendString:AthL(@"\nTaxa do firmware indisponível")];
 if(self.linkUp && number(@"Ath10kLinkNoiseValid").boolValue && noiseAge && noiseAge.unsignedLongLongValue<=30000)
  [text appendFormat:AthL(@" · ruído %d dBm (%.1f s)"),static_cast<int32_t>(number(@"Ath10kLinkNoiseDbm").unsignedIntValue),noiseAge.doubleValue/1000];
 else [text appendString:AthL(@" · ruído indisponível")];
 [text appendFormat:AthL(@"\nPCIe idle %@ · acordar/repousar %@/%@ · falhas %@\nFirmware: estatísticas %@ · formato não interpretado %@ · eventos desconhecidos %@ · RF bloqueado %@"),
  number(@"Ath10kPCIeIdleEnabled").boolValue?AthL(@"habilitado"):AthL(@"desativado"),number(@"Ath10kPCIeTargetWakes"),number(@"Ath10kPCIeTargetSleeps"),number(@"Ath10kPCIeWakeFailures"),
  number(@"Ath10kFirmwareStatsDecoded"),number(@"Ath10kFirmwareStatsUnsupported"),number(@"Ath10kWMIUnknownEvents"),number(@"Ath10kWMIRFKill").boolValue?AthL(@"sim"):AthL(@"não")];
 if(number(@"Ath10kWMITemperatureEvents").unsignedIntValue)
  [text appendFormat:AthL(@" · temperatura %d °C"),static_cast<int32_t>(number(@"Ath10kWMITemperatureCelsius").unsignedIntValue)];
 _radioDiagnostics=text;
}
-(void)tick:(NSTimer *)timer {
 (void)timer;[self pollDriver];[self updatePollingTimer];
}
-(void)pollDriver {
 if(_sleeping || !_running)return;CFTimeInterval now=CFAbsoluteTimeGetCurrent();
 if(!_driver){if(now>=_retryAt)[self openDriver];return;}
 AthControl::Response st{};if([self call:AthControl::Status request:nullptr response:&st]){[self closeDriver];self.status=AthL(@"Comunicação interrompida. Aguardando o driver…");return;}
 const BOOL wasLinkUp=self.linkUp;
 self.extensionsAvailable=(st.flags&512)!=0;self.linkUp=(st.flags&4)!=0;self.scanning=(st.flags&256)!=0;
 if(wasLinkUp!=self.linkUp){self.connectionPHY=@"";_radioDiagnosticsBSSID=nil;}
 uint32_t infoBits=0;BOOL scanTerminalFailure=NO,radioInfoValid=NO;AthControl::Response info{};
 if(self.extensionsAvailable && ![self call:AthControl::Info request:nullptr response:&info] && info.length>=84){
  radioInfoValid=YES;
  uint32_t capabilities=read32(info.data);self.radioOptionsAvailable=(capabilities&64)!=0;self.hiddenSSIDAvailable=(capabilities&128)!=0;self.stationDFSAvailable=(capabilities&256)!=0;
  if(self.radioOptionsAvailable && info.length>=108 && ((read32(info.data+84)&1)!=0)!=self.powerSaving){AthControl::Request q{};q.index=self.powerSaving?1:0;[self call:AthControl::RadioOptions request:&q response:nullptr];}
  uint32_t gen=read32(info.data+4);
  uint32_t scanFlags=(info.length>=112 && (capabilities&512))?read32(info.data+108):((st.flags&2)?1u:0u);
  if(_scanFreshness.observe(gen,(scanFlags&1)!=0,(scanFlags&2)!=0,(scanFlags&4)!=0)){[self loadRows:st];_generation=gen;++self.scanCompletionSerial;}
  self.scanSucceeded=_scanFreshness.valid;scanTerminalFailure=(scanFlags&1) && (scanFlags&6);
  self.channel=read32(info.data+8);self.signalDbm=(int32_t)read32(info.data+12);self.channelWidth=read32(info.data+16);self.spatialStreams=read32(info.data+20);infoBits=read32(info.data+28);
  if(self.linkUp && info.data[32]<=32 && (!self.connectedSSID.length || memcmp(_radioPeer,st.bssid,6))){self.connectedSSID=[[NSString alloc] initWithBytes:info.data+33 length:info.data[32] encoding:NSUTF8StringEncoding]?:AthL(@"Rede associada");self.connectedBSSID=macString(st.bssid);memcpy(_radioPeer,st.bssid,6);}
  char version[17]{};memcpy(version,info.data+68,16);self.driverVersion=[NSString stringWithUTF8String:version]?:@"";
 }else if(!_loaded && (st.flags&2)){[self loadRows:st];self.scanSucceeded=YES;++self.scanCompletionSerial;}
 if(!radioInfoValid){self.channel=0;self.channelWidth=0;self.spatialStreams=0;}
 if(!self.interfaceName.length && now-_openedAt>1)[self findInterface];
 self.diagnostics=[NSString stringWithFormat:AthL(@"App %@ · ABI %u · Kext %@\nRuntime %@ · Scan %@ (geração %u)\nInterface %@ · Link %@ · Associação %u · Segurança %u\nCanal %ld · largura %ld MHz · NSS %ld · RSSI estimado %ld dBm\nRedes %u · Estado %s"),[[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"—",st.version,self.driverVersion,(st.flags&1)?AthL(@"ativo"):AthL(@"parado"),self.scanning?AthL(@"em curso"):(scanTerminalFailure?AthL(@"falhou/cancelado"):((st.flags&2)?AthL(@"concluído"):AthL(@"inicial"))),_generation,self.interfaceName,self.linkUp?AthL(@"ativo"):AthL(@"inativo"),st.stage,st.phase,(long)self.channel,(long)self.channelWidth,(long)self.spatialStreams,(long)self.signalDbm,st.count,st.error];
 if(info.length>=108)self.diagnostics=[self.diagnostics stringByAppendingFormat:AthL(@"\nEconomia STA %@ · TX %.1f dBm · limite AP %u dB · perdas do AP %u"),(read32(info.data+84)&2)?AthL(@"ativa"):AthL(@"desativada"),read32(info.data+92)/2.0,read32(info.data+96),read32(info.data+88)];
 [self loadRadioDiagnostics:now];if(_radioDiagnostics.length)self.diagnostics=[self.diagnostics stringByAppendingString:_radioDiagnostics];
 self.canConnect=self.scanSucceeded&&(st.flags&1)&&(st.flags&2)&&st.stage==0&&!_session&&!self.scanning;
 self.canDisconnect=_session && self.linkUp && (!_secure || st.phase==5) && !_disconnecting;self.canCancel=_session&&!_disconnecting;self.editingEnabled=!_session;
 if(!(st.flags&1)){
  if(_session){[self clearSession];_failed=YES;}self.status=[NSString stringWithFormat:AthL(@"Kext interrompida: %s."),st.error];
  if(self.autoRecover && self.extensionsAvailable && !(infoBits&3))[self recover];return;
 }
 if(_disconnecting || (_session && st.stage==0)){
  if((st.flags&64)||st.stage!=0)return;
  [self clearSession];self.linkUp=NO;self.connectedSSID=@"";self.connectedBSSID=@"";self.status=_failureMessage?:AthL(@"Desconectado. A interface está pronta para outra rede.");return;
 }
 if(!_session && scanTerminalFailure){self.status=AthL(@"Varredura falhou ou foi cancelada. Atualize para obter uma nova lista de redes.");return;}
 if(!_session){if(!_failed)self.status=self.scanning?AthL(@"Pesquisando redes…"):((st.flags&2)?AthL(@"Selecione uma rede para conectar."):AthL(@"Aguardando a varredura inicial…"));return;}
 if(!_authorized && now-_connectedAt>25){[self fail:AthL(@"A conexão não terminou em 25 segundos. Confira a senha e o sinal; a sessão será liberada.")];return;}
 if(_secure){
  if(_candidateAt && now-_candidateAt>5 && _supplicant.pairwisePending()){
   _supplicant.cancelPairwiseAttempt();_candidateAt=0;_pendingLength=0;AthSecurity::wipe(_pending,sizeof(_pending));
  }
  if(!_pendingLength && !_keyOperation){AthControl::Response rx{};
   if(![self call:AthControl::ReceiveEAPOL request:nullptr response:&rx]){
    auto result=_supplicant.receive(rx.data,rx.length);
    if(result!=AthSecurity::Supplicant<MacCrypto>::Ignore && !_jobAt)_jobAt=now;
    if(result==AthSecurity::Supplicant<MacCrypto>::Fatal){[self fail:[NSString stringWithFormat:AthL(@"Falha WPA2: %s."),_supplicant.error]];return;}
    if(_supplicant.pairwisePending()&&!_candidateAt)_candidateAt=now;
    if(result==AthSecurity::Supplicant<MacCrypto>::Keys || result==AthSecurity::Supplicant<MacCrypto>::GroupKeys || result==AthSecurity::Supplicant<MacCrypto>::PairKeys){
     _keyOperation=result==AthSecurity::Supplicant<MacCrypto>::Keys?AthControl::InstallKeys:(result==AthSecurity::Supplicant<MacCrypto>::GroupKeys?AthControl::RekeyGroup:AthControl::RekeyPair);
     if(_keyOperation!=AthControl::InstallKeys&&!self.extensionsAvailable){[self fail:AthL(@"A renovação WPA2 exige Ath10kMac 0.0.73.") ];return;}
     memcpy(_pendingKeys,_supplicant.keys,39);AthSecurity::wipe(_supplicant.keys,sizeof(_supplicant.keys));_candidateAt=0;
    }
    if(result!=AthSecurity::Supplicant<MacCrypto>::Ignore){
     if(_supplicant.outputLength>sizeof(_pending)){[self fail:AthL(@"Resposta EAPOL excedeu o limite.") ];return;}
     memcpy(_pending,_supplicant.output,_supplicant.outputLength);_pendingLength=_supplicant.outputLength;
    }
   }
  }
  if(_jobAt && now-_jobAt>8 && (_pendingLength||_keyOperation)){[self fail:AthL(@"A renovação/resposta WPA2 não foi confirmada em oito segundos.") ];return;}
  if((_pendingLength||_keyOperation) && self.extensionsAvailable&&!_held){AthControl::Request hold{};hold.index=1;if(![self call:AthControl::SecurityHold request:&hold response:nullptr])_held=YES;}
  bool keySubmitted=false;
  if(_keyOperation){AthControl::Request keys{};keys.length=39;memcpy(keys.data,_pendingKeys,39);
   kern_return_t r=[self call:_keyOperation request:&keys response:nullptr];AthSecurity::wipe(keys.data,sizeof(keys.data));
   if(!r){keySubmitted=true;_waitPhase=_keyOperation==AthControl::InstallKeys?3:5;_keyOperation=0;AthSecurity::wipe(_pendingKeys,sizeof(_pendingKeys));}
   else if(r!=kIOReturnBusy&&r!=kIOReturnNotReady){[self fail:AthL(@"A kext rejeitou a chave nova. A sessão será encerrada sem reinstalar a chave.") ];return;}
  }
  // st was read before submitting the key. A rekey starts from phase 5, so
  // require a fresh status poll before treating phase 5 as confirmation.
  if(_pendingLength && !_keyOperation && !keySubmitted && (!_waitPhase||st.phase>=_waitPhase)){
   AthControl::Request tx{};tx.length=(uint32_t)_pendingLength;memcpy(tx.data,_pending,_pendingLength);
   kern_return_t r=[self call:AthControl::SendEAPOL request:&tx response:nullptr];
   if(!r){if(_waitPhase==3)_m4Sent=YES;_pendingLength=0;_waitPhase=0;AthSecurity::wipe(_pending,sizeof(_pending));}
   else if(r!=kIOReturnBusy&&r!=kIOReturnNotReady){[self fail:AthL(@"Falha ao transmitir EAPOL.") ];return;}
  }
  if(!_pendingLength && !_keyOperation)_jobAt=0;
  if(_held && !_pendingLength&&!_keyOperation&&!(st.flags&8)){AthControl::Request hold{};[self call:AthControl::SecurityHold request:&hold response:nullptr];_held=NO;}
  if(_m4Sent&&!_authorized&&!(st.flags&8)&&st.phase==3){if(![self call:AthControl::Authorize request:nullptr response:nullptr])_authorized=YES;}
 }
 if(self.linkUp){_authorized=YES;self.status=AthL(@"Associado. Verificando o endereço IP da interface…");}
 else self.status=[NSString stringWithFormat:AthL(@"Conectando… associação %u, segurança %u."),st.stage,st.phase];
}
-(void)shutdown {_running=NO;[_timer invalidate];_timer=nil;if(_session&&self.extensionsAvailable)[self call:AthControl::Cancel request:nullptr response:nullptr];[self closeDriver];}
@end
