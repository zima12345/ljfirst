/*
 * 串口通信测试页面
 * 用于测试集成的通信管理器的串口功能
 */
import { 
  communicationManager, 
  CommunicationType, 
  CommunicationStatus, 
  CommunicationData, 
  SerialConfig 
} from '../lib/CommunicationManager';
import router from '@ohos.router';
import promptAction from '@ohos.promptAction';

@Entry
@Component
struct SerialTestPage {
  @State serialStatus: CommunicationStatus = CommunicationStatus.DISCONNECTED;
  @State serialLog: string[] = [];
  @State isConnected: boolean = false;
  @State isLoading: boolean = false;
  @State receivedData: string = '';
  
  // 串口配置
  @State serialPort: string = '/dev/ttyS0';
  @State baudRate: number = 9600;
  @State readInterval: number = 100;
  @State sendData: string = '01 04 00 00 00 02 71 CB';
  @State sendFormat: string = 'hex'; // hex or text
  @State autoSend: boolean = false;
  @State autoSendInterval: number = 5000;
  
  private scroller: Scroller = new Scroller();
  private autoSendTimer: number = -1;

  aboutToAppear() {
    this.setupCallbacks();
  }

  aboutToDisappear() {
    this.closeSerial();
  }

  /**
   * 设置回调函数
   */
  setupCallbacks() {
    communicationManager.onDataReceived((data: CommunicationData) => {
      if (data.type === CommunicationType.SERIAL) {
        this.handleSerialData(data);
      }
    });

    communicationManager.onStatusChanged((type: CommunicationType, status: CommunicationStatus, error?: string) => {
      if (type === CommunicationType.SERIAL) {
        this.serialStatus = status;
        this.isConnected = status === CommunicationStatus.CONNECTED;
        
        if (error) {
          this.addLog(`串口状态变化: ${status} - ${error}`);
        } else {
          this.addLog(`串口状态变化: ${status}`);
        }
      }
    });
  }

  /**
   * 处理串口数据
   */
  handleSerialData(data: CommunicationData) {
    const serialData: ESObject = data.data;
    
    if (serialData.action === 'write') {
      const writeData = serialData.data as number[];
      const hexStr = writeData.map(byte => byte.toString(16).padStart(2, '0')).join(' ').toUpperCase();
      this.addLog(`发送数据: ${hexStr} (${writeData.length} 字节)`);
    } else if (serialData.data) {
      const receivedBytes = serialData.data as number[];
      const hexStr = receivedBytes.map(byte => byte.toString(16).padStart(2, '0')).join(' ').toUpperCase();
      const asciiStr = receivedBytes.map(byte => byte >= 32 && byte <= 126 ? String.fromCharCode(byte) : '.').join('');
      
      this.receivedData = hexStr;
      this.addLog(`接收数据: ${hexStr} (${receivedBytes.length} 字节)`);
      this.addLog(`ASCII: ${asciiStr}`);
    }
  }

  /**
   * 添加日志
   */
  addLog(message: string) {
    const timestamp = new Date().toLocaleTimeString();
    this.serialLog.push(`[${timestamp}] ${message}`);
    // 保持日志数量在合理范围内
    if (this.serialLog.length > 100) {
      this.serialLog.shift();
    }
  }

  /**
   * 打开串口
   */
  async openSerial() {
    if (this.isConnected) {
      promptAction.showToast({ message: '串口已经打开' });
      return;
    }

    if (!this.serialPort.startsWith('/dev/')) {
      promptAction.showToast({ message: '请输入正确的串口地址' });
      return;
    }

    this.isLoading = true;
    this.addLog(`打开串口: ${this.serialPort}, 波特率: ${this.baudRate}`);
    
    try {
      const config: SerialConfig = {
        port: this.serialPort,
        baudRate: this.baudRate,
        readInterval: this.readInterval
      };

      await communicationManager.init({ serial: config });
      this.addLog('串口打开成功');
      promptAction.showToast({ message: '串口打开成功' });
      
      if (this.autoSend) {
        this.startAutoSend();
      }
    } catch (error) {
      this.addLog(`串口打开失败: ${error.message}`);
      promptAction.showToast({ message: '串口打开失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 关闭串口
   */
  async closeSerial() {
    if (!this.isConnected) {
      promptAction.showToast({ message: '串口未打开' });
      return;
    }

    this.isLoading = true;
    this.addLog('关闭串口');
    
    try {
      this.stopAutoSend();
      await communicationManager.destroy();
      this.addLog('串口关闭成功');
      promptAction.showToast({ message: '串口关闭成功' });
    } catch (error) {
      this.addLog(`串口关闭失败: ${error.message}`);
      promptAction.showToast({ message: '串口关闭失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 解析16进制字符串为数字数组
   */
  parseHexString(hexStr: string): number[] {
    const bytes: number[] = [];
    const cleanHex = hexStr.replace(/\s+/g, '');
    
    for (let i = 0; i < cleanHex.length; i += 2) {
      const byte = parseInt(cleanHex.substring(i, i + 2), 16);
      if (!isNaN(byte)) {
        bytes.push(byte);
      }
    }
    
    return bytes;
  }

  /**
   * 发送数据
   */
  async sendSerialData() {
    if (!this.isConnected) {
      promptAction.showToast({ message: '请先打开串口' });
      return;
    }

    if (!this.sendData.trim()) {
      promptAction.showToast({ message: '请输入要发送的数据' });
      return;
    }

    this.isLoading = true;
    
    try {
      let dataToSend: number[] = [];
      
      if (this.sendFormat === 'hex') {
        dataToSend = this.parseHexString(this.sendData);
        if (dataToSend.length === 0) {
          promptAction.showToast({ message: '16进制数据格式错误' });
          return;
        }
      } else {
        // 文本格式
        dataToSend = Array.from(this.sendData).map(char => char.charCodeAt(0));
      }

      await communicationManager.sendSerial(dataToSend);
      this.addLog('数据发送成功');
      promptAction.showToast({ message: '数据发送成功' });
    } catch (error) {
      this.addLog(`数据发送失败: ${error.message}`);
      promptAction.showToast({ message: '数据发送失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 发送预设命令
   */
  async sendPresetCommand(command: string, description: string) {
    this.sendData = command;
    this.addLog(`发送预设命令: ${description}`);
    await this.sendSerialData();
  }

  /**
   * 开始自动发送
   */
  startAutoSend() {
    if (this.autoSendTimer !== -1) {
      clearInterval(this.autoSendTimer);
    }
    
    this.autoSendTimer = setInterval(() => {
      if (this.isConnected && this.sendData.trim()) {
        this.sendSerialData();
      }
    }, this.autoSendInterval);
    
    this.addLog(`开始自动发送，间隔: ${this.autoSendInterval}ms`);
  }

  /**
   * 停止自动发送
   */
  stopAutoSend() {
    if (this.autoSendTimer !== -1) {
      clearInterval(this.autoSendTimer);
      this.autoSendTimer = -1;
      this.addLog('停止自动发送');
    }
  }

  /**
   * 清空日志
   */
  clearLog() {
    this.serialLog = [];
    this.receivedData = '';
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
        
        Text('串口通信测试')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center)
        
        Blank()
        
        // 状态指示器
        Row() {
          Circle({ width: 12, height: 12 })
            .fill(this.isConnected ? '#00AA00' : '#FF0000')
          Text(this.serialStatus)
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
          // 串口配置区域
          Column() {
            Text('串口配置')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            // 串口地址
            Row() {
              Text('串口地址:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '请输入串口地址', text: this.serialPort })
                .layoutWeight(1)
                .enabled(!this.isConnected)
                .onChange((value: string) => {
                  this.serialPort = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 波特率
            Row() {
              Text('波特率:')
                .fontSize(14)
                .width(80)
                             Select([
                 { value: '9600' },
                 { value: '19200' },
                 { value: '38400' },
                 { value: '57600' },
                 { value: '115200' }
               ])
                .selected(this.baudRate === 9600 ? 0 : 
                         this.baudRate === 19200 ? 1 : 
                         this.baudRate === 38400 ? 2 : 
                         this.baudRate === 57600 ? 3 : 4)
                .value(this.baudRate.toString())
                .font({ size: 14 })
                .fontColor('#333333')
                .selectedOptionFont({ size: 14 })
                .optionFont({ size: 14 })
                .enabled(!this.isConnected)
                .onSelect((index: number, value: string) => {
                  this.baudRate = parseInt(value);
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 读取间隔
            Row() {
              Text('读取间隔:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '毫秒', text: this.readInterval.toString() })
                .layoutWeight(1)
                .type(InputType.Number)
                .enabled(!this.isConnected)
                .onChange((value: string) => {
                  const interval = parseInt(value);
                  if (!isNaN(interval) && interval > 0) {
                    this.readInterval = interval;
                  }
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 连接按钮
            Row() {
              Button(this.isConnected ? '关闭串口' : '打开串口')
                .width(120)
                .height(40)
                .backgroundColor(this.isConnected ? '#FF3B30' : '#007DFF')
                .enabled(!this.isLoading)
                .onClick(() => {
                  if (this.isConnected) {
                    this.closeSerial();
                  } else {
                    this.openSerial();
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

          // 数据发送区域
          Column() {
            Text('数据发送')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            // 发送格式选择
            Row() {
              Text('数据格式:')
                .fontSize(14)
                .width(80)
              Radio({ value: 'hex', group: 'dataFormat' })
                .checked(this.sendFormat === 'hex')
                .onChange((isChecked: boolean) => {
                  if (isChecked) {
                    this.sendFormat = 'hex';
                  }
                })
              Text('16进制')
                .fontSize(14)
                .margin({ left: 5, right: 15 })
              Radio({ value: 'text', group: 'dataFormat' })
                .checked(this.sendFormat === 'text')
                .onChange((isChecked: boolean) => {
                  if (isChecked) {
                    this.sendFormat = 'text';
                  }
                })
              Text('文本')
                .fontSize(14)
                .margin({ left: 5 })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 发送数据输入
            Column() {
              Text(this.sendFormat === 'hex' ? '发送数据 (16进制，空格分隔):' : '发送数据 (文本):')
                .fontSize(14)
                .alignSelf(ItemAlign.Start)
                .margin({ bottom: 5 })
              TextArea({ 
                placeholder: this.sendFormat === 'hex' ? '例如: 01 04 00 00 00 02 71 CB' : '例如: Hello World',
                text: this.sendData 
              })
                .width('100%')
                .height(80)
                .enabled(this.isConnected)
                .onChange((value: string) => {
                  this.sendData = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 自动发送设置
            Row() {
              Checkbox({ name: 'autoSend', group: 'autoSend' })
                .select(this.autoSend)
                .selectedColor('#007DFF')
                .onChange((value: boolean) => {
                  this.autoSend = value;
                  if (value && this.isConnected) {
                    this.startAutoSend();
                  } else {
                    this.stopAutoSend();
                  }
                })
              Text('自动发送')
                .fontSize(14)
                .margin({ left: 5, right: 10 })
              Text('间隔:')
                .fontSize(14)
                .margin({ right: 5 })
              TextInput({ placeholder: '毫秒', text: this.autoSendInterval.toString() })
                .width(80)
                .type(InputType.Number)
                .fontSize(14)
                .onChange((value: string) => {
                  const interval = parseInt(value);
                  if (!isNaN(interval) && interval >= 1000) {
                    this.autoSendInterval = interval;
                  }
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 发送按钮
            Row() {
              Button('发送数据')
                .width(120)
                .height(40)
                .backgroundColor('#36D')
                .enabled(this.isConnected && !this.isLoading)
                .onClick(() => {
                  this.sendSerialData();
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
          .margin({ bottom: 10 })

          // 预设命令区域
          Column() {
            Text('预设命令')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceEvenly }) {
              Button('读取保持寄存器')
                .width(120)
                .height(35)
                .backgroundColor('#FF9500')
                .fontSize(12)
                .enabled(this.isConnected)
                .onClick(() => {
                  this.sendPresetCommand('01 04 00 00 00 02 71 CB', '读取保持寄存器');
                })

              Button('读取输入寄存器')
                .width(120)
                .height(35)
                .backgroundColor('#FF9500')
                .fontSize(12)
                .enabled(this.isConnected)
                .onClick(() => {
                  this.sendPresetCommand('01 03 00 00 00 02 C4 0B', '读取输入寄存器');
                })

              Button('写入单个寄存器')
                .width(120)
                .height(35)
                .backgroundColor('#FF9500')
                .fontSize(12)
                .enabled(this.isConnected)
                .onClick(() => {
                  this.sendPresetCommand('01 06 00 00 00 01 48 0A', '写入单个寄存器');
                })

              Button('心跳包')
                .width(120)
                .height(35)
                .backgroundColor('#FF9500')
                .fontSize(12)
                .enabled(this.isConnected)
                .onClick(() => {
                  this.sendPresetCommand('AA BB CC DD', '心跳包');
                })
            }
            .margin({ bottom: 10 })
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

          // 接收数据显示
          if (this.receivedData) {
            Column() {
              Text('最新接收数据')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .margin({ bottom: 10 })
                .alignSelf(ItemAlign.Start)

              Text(this.receivedData)
                .fontSize(16)
                .fontColor('#007DFF')
                .fontWeight(FontWeight.Bold)
                .width('100%')
                .backgroundColor('#F8F8F8')
                .padding(15)
                .borderRadius(4)
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(8)
            .margin({ bottom: 10 })
          }

          // 数据日志区域
          Column() {
            Row() {
              Text('通信日志')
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
              ForEach(this.serialLog.slice().reverse(), (log: string, index: number) => {
                ListItem() {
                  Text(log)
                    .fontSize(11)
                    .fontColor(log.includes('接收') ? '#007DFF' : 
                             log.includes('发送') ? '#36D' : '#666666')
                    .width('100%')
                    .padding({ top: 3, bottom: 3 })
                    .maxLines(2)
                }
              }, (log: string, index: number) => `${index}-${log}`)
            }
            .width('100%')
            .height(300)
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