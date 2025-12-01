/*
 * MQTT通信测试页面
 * 用于测试集成的通信管理器的MQTT功能
 */
import { 
  communicationManager, 
  CommunicationType, 
  CommunicationStatus, 
  CommunicationData, 
  MqttConfig 
} from '../lib/CommunicationManager';
import { MqttQos } from '@ohos/mqtt';
import router from '@ohos.router';
import promptAction from '@ohos.promptAction';

@Entry
@Component
struct MqttTestPage {
  @State mqttStatus: CommunicationStatus = CommunicationStatus.DISCONNECTED;
  @State messageLog: string[] = [];
  @State isConnected: boolean = false;
  @State isLoading: boolean = false;
  
  // MQTT配置
  @State brokerUrl: string = 'mqtt://broker.emqx.io:1883';
  @State clientId: string = 'HarmonyOS-Gateway-Test';
  @State username: string = '';
  @State password: string = '';
  @State topic: string = 'harmonyos/test/topic';
  @State qos: number = 1;
  @State publishMessage: string = '01 04 04 00 F9 02 4A AB 22';
  @State subscribeTopic: string = 'harmonyos/test/topic';
  
  private scroller: Scroller = new Scroller();

  aboutToAppear() {
    this.setupCallbacks();
  }

  aboutToDisappear() {
    this.disconnectMqtt();
  }

  /**
   * 设置回调函数
   */
  setupCallbacks() {
    communicationManager.onDataReceived((data: CommunicationData) => {
      if (data.type === CommunicationType.MQTT) {
        this.handleMqttData(data);
      }
    });

    communicationManager.onStatusChanged((type: CommunicationType, status: CommunicationStatus, error?: string) => {
      if (type === CommunicationType.MQTT) {
        this.mqttStatus = status;
        this.isConnected = status === CommunicationStatus.CONNECTED;
        
        if (error) {
          this.addLog(`MQTT状态变化: ${status} - ${error}`);
        } else {
          this.addLog(`MQTT状态变化: ${status}`);
        }
      }
    });
  }

  /**
   * 处理MQTT数据
   */
  handleMqttData(data: CommunicationData) {
    const mqttData: ESObject = data.data;
    
    if (mqttData.action === 'publish') {
      this.addLog(`消息发送成功: ${mqttData.message} -> ${mqttData.topic}`);
    } else if (mqttData.content) {
      this.addLog(`收到消息: ${mqttData.content}`);
    }
  }

  /**
   * 添加日志
   */
  addLog(message: string) {
    const timestamp = new Date().toLocaleTimeString();
    this.messageLog.push(`[${timestamp}] ${message}`);
    // 保持日志数量在合理范围内
    if (this.messageLog.length > 50) {
      this.messageLog.shift();
    }
  }

  /**
   * 连接MQTT服务器
   */
  async connectMqtt() {
    if (this.isConnected) {
      promptAction.showToast({ message: '已经连接到MQTT服务器' });
      return;
    }

    this.isLoading = true;
    this.addLog(`连接MQTT服务器: ${this.brokerUrl}`);
    
    try {
      const config: MqttConfig = {
        url: this.brokerUrl,
        clientId: this.clientId,
        userName: this.username || undefined,
        password: this.password || undefined,
        topic: this.subscribeTopic,
        qos: this.qos as MqttQos,
        autoReconnect: true
      };

      await communicationManager.init({ mqtt: config });
      this.addLog('MQTT连接成功');
      promptAction.showToast({ message: 'MQTT连接成功' });
    } catch (error) {
      this.addLog(`MQTT连接失败: ${error.message}`);
      promptAction.showToast({ message: 'MQTT连接失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 断开MQTT连接
   */
  async disconnectMqtt() {
    if (!this.isConnected) {
      promptAction.showToast({ message: '未连接到MQTT服务器' });
      return;
    }

    this.isLoading = true;
    this.addLog('断开MQTT连接');
    
    try {
      await communicationManager.destroy();
      this.addLog('MQTT连接已断开');
      promptAction.showToast({ message: 'MQTT连接已断开' });
    } catch (error) {
      this.addLog(`断开MQTT连接失败: ${error.message}`);
      promptAction.showToast({ message: '断开连接失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 发布消息
   */
  async publishMqttMessage() {
    if (!this.isConnected) {
      promptAction.showToast({ message: '请先连接到MQTT服务器' });
      return;
    }

    if (!this.publishMessage.trim()) {
      promptAction.showToast({ message: '请输入要发送的消息' });
      return;
    }

    this.isLoading = true;
    this.addLog(`发布消息: ${this.publishMessage} -> ${this.topic}`);
    
    try {
      await communicationManager.sendMqtt(this.publishMessage, this.topic);
      this.addLog('消息发布成功');
      promptAction.showToast({ message: '消息发布成功' });
    } catch (error) {
      this.addLog(`消息发布失败: ${error.message}`);
      promptAction.showToast({ message: '消息发布失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 发送测试消息
   */
  async sendTestMessage() {
    const testMessages = [
      '{"type": "sensor", "temperature": 25.5, "humidity": 60}',
      '{"type": "status", "device": "gateway", "online": true}',
      '{"type": "alert", "level": "warning", "message": "Low battery"}',
      '{"type": "heartbeat", "timestamp": ' + Date.now() + '}'
    ];

    const randomMessage = testMessages[Math.floor(Math.random() * testMessages.length)];
    this.publishMessage = randomMessage;
    await this.publishMqttMessage();
  }

  /**
   * 清空日志
   */
  clearLog() {
    this.messageLog = [];
    this.addLog('日志已清空');
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Button('返回')
          .fontSize(16)
          .width(60)
          .height(35)
          .backgroundColor('#FF6B6B')
          .onClick(() => {
            router.back();
          })
        
        Blank()
        
        Text('MQTT通信测试')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center)
        
        Blank()
        
        // 状态指示器
        Row() {
          Circle({ width: 12, height: 12 })
            .fill(this.isConnected ? '#00AA00' : '#FF0000')
          Text(this.mqttStatus)
            .fontSize(12)
            .margin({ left: 5 })
        }
      }
      .width('100%')
      .height(50)
      .padding({ left: 16, right: 16 })
      .backgroundColor('#F5F5F5')

      Scroll(this.scroller) {
        Column() {
          // 连接配置区域
          Column() {
            Text('连接配置')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            // Broker URL
            Row() {
              Text('Broker URL:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '请输入MQTT Broker地址', text: this.brokerUrl })
                .layoutWeight(1)
                .enabled(!this.isConnected)
                .onChange((value: string) => {
                  this.brokerUrl = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // Client ID
            Row() {
              Text('Client ID:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '请输入客户端ID', text: this.clientId })
                .layoutWeight(1)
                .enabled(!this.isConnected)
                .onChange((value: string) => {
                  this.clientId = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // Username & Password
            Row() {
              Text('用户名:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '可选', text: this.username })
                .layoutWeight(1)
                .enabled(!this.isConnected)
                .onChange((value: string) => {
                  this.username = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            Row() {
              Text('密码:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '可选', text: this.password })
                .layoutWeight(1)
                .type(InputType.Password)
                .enabled(!this.isConnected)
                .onChange((value: string) => {
                  this.password = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // Subscribe Topic
            Row() {
              Text('订阅主题:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '请输入订阅主题', text: this.subscribeTopic })
                .layoutWeight(1)
                .enabled(!this.isConnected)
                .onChange((value: string) => {
                  this.subscribeTopic = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

                         // QoS
             Row() {
               Text('QoS:')
                 .fontSize(14)
                 .width(80)
               Select([
                 { value: 'QoS 0 (最多一次)' },
                 { value: 'QoS 1 (至少一次)' },
                 { value: 'QoS 2 (恰好一次)' }
               ])
                .selected(this.qos)
                .value('QoS ' + this.qos)
                .font({ size: 14 })
                .fontColor('#333333')
                .selectedOptionFont({ size: 14 })
                .optionFont({ size: 14 })
                .enabled(!this.isConnected)
                .onSelect((index: number, value: string) => {
                  this.qos = index;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 连接按钮
            Row() {
              Button(this.isConnected ? '断开连接' : '连接服务器')
                .width(120)
                .height(40)
                .backgroundColor(this.isConnected ? '#FF3B30' : '#007DFF')
                .enabled(!this.isLoading)
                .onClick(() => {
                  if (this.isConnected) {
                    this.disconnectMqtt();
                  } else {
                    this.connectMqtt();
                  }
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .margin({ top: 10 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(8)
          .margin({ top: 10, bottom: 10 })

          // 消息发布区域
          Column() {
            Text('消息发布')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            // 发布主题
            Row() {
              Text('发布主题:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '请输入发布主题', text: this.topic })
                .layoutWeight(1)
                .enabled(this.isConnected)
                .onChange((value: string) => {
                  this.topic = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 消息内容
            Column() {
              Text('消息内容:')
                .fontSize(14)
                .alignSelf(ItemAlign.Start)
                .margin({ bottom: 5 })
              TextArea({ placeholder: '请输入要发送的消息', text: this.publishMessage })
                .width('100%')
                .height(100)
                .enabled(this.isConnected)
                .onChange((value: string) => {
                  this.publishMessage = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 发布按钮
            Flex({ justifyContent: FlexAlign.SpaceEvenly }) {
                             Button('发布消息')
                 .width(120)
                 .height(40)
                 .backgroundColor('#36D')
                 .enabled(this.isConnected && !this.isLoading)
                 .onClick(() => {
                   this.publishMqttMessage();
                 })

              Button('发送测试消息')
                .width(120)
                .height(40)
                .backgroundColor('#FF9500')
                .enabled(this.isConnected && !this.isLoading)
                .onClick(() => {
                  this.sendTestMessage();
                })
            }
            .width('100%')
            .margin({ top: 10 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(8)
          .margin({ bottom: 10 })

          // 加载状态
          if (this.isLoading) {
            Row() {
              LoadingProgress()
                .color('#007DFF')
                .width(30)
                .height(30)
              Text('处理中...')
                .fontSize(16)
                .margin({ left: 10 })
            }
            .justifyContent(FlexAlign.Center)
            .width('100%')
            .height(60)
            .backgroundColor('#FFFFFF')
            .borderRadius(8)
            .margin({ bottom: 10 })
          }

          // 消息日志区域
          Column() {
            Row() {
              Text('消息日志')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .layoutWeight(1)
              
              Button('清空日志')
                .width(80)
                .height(30)
                .backgroundColor('#8E8E93')
                .fontSize(12)
                .onClick(() => {
                  this.clearLog();
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            List() {
              ForEach(this.messageLog.slice().reverse(), (log: string, index: number) => {
                ListItem() {
                  Text(log)
                    .fontSize(12)
                    .fontColor('#666666')
                    .width('100%')
                    .padding({ top: 4, bottom: 4 })
                    .maxLines(3)
                }
              }, (log: string, index: number) => `${index}-${log}`)
            }
            .width('100%')
            .height(250)
            .backgroundColor('#F8F8F8')
            .borderRadius(4)
            .padding(10)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(8)
          .margin({ bottom: 10 })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .layoutWeight(1)
      .backgroundColor('#F0F0F0')
    }
    .width('100%')
    .height('100%')
  }
} 