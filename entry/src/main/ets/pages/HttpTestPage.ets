/*
 * HTTP通信测试页面
 * 用于测试集成的通信管理器的HTTP功能
 */
import { 
  communicationManager, 
  CommunicationType, 
  CommunicationStatus, 
  CommunicationData, 
  HttpConfig 
} from '../lib/CommunicationManager';
import router from '@ohos.router';
import promptAction from '@ohos.promptAction';
import { BusinessError } from '@kit.BasicServicesKit';
import { HttpResponse } from '../lib/HTTPmodule';

@Entry
@Component
struct HttpTestPage {
  @State httpStatus: CommunicationStatus = CommunicationStatus.DISCONNECTED;
  @State requestLog: string[] = [];
  @State responseData: string = '';
  @State isLoading: boolean = false;
  // @State baseUrl: string = 'https://whyta.cn';
  // @State requestUrl: string = '/api/yiyan?key=36de5db81215';
  @State baseUrl: string = 'https://webhook.uutool.cn/6f0c7207-d064-4c65-8d2c-16d7234c69e1';
  @State requestUrl: string = '/6f0c7207-d064-4c65-8d2c-16d7234c69e1';
  @State postData: string = '{"test": ""}';
  
  private scroller: Scroller = new Scroller();

  aboutToAppear() {
    this.initHttpModule();
    this.setupCallbacks();
  }

  aboutToDisappear() {
    communicationManager.destroy();
  }

  /**
   * 初始化HTTP模块
   */
  async initHttpModule() {
    try {
      const config: HttpConfig = {
        baseURL: this.baseUrl,
        timeout: 10000,
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'HarmonyOS-Gateway/1.0'
        }
      };

      await communicationManager.init({ http: config });
      this.addLog('HTTP模块初始化成功');
    } catch (error) {
      this.addLog(`HTTP模块初始化失败: ${error.message}`);
    }
  }

  /**
   * 设置回调函数
   */
  setupCallbacks() {
    communicationManager.onDataReceived((data: CommunicationData) => {
      if (data.type === CommunicationType.HTTP) {
        this.handleHttpData(data);
      }
    });

    communicationManager.onStatusChanged((type: CommunicationType, status: CommunicationStatus, error?: string) => {
      if (type === CommunicationType.HTTP) {
        this.httpStatus = status;
        if (error) {
          this.addLog(`HTTP状态变化: ${status} - ${error}`);
        } else {
          this.addLog(`HTTP状态变化: ${status}`);
        }
      }
    });
  }

  /**
   * 处理HTTP数据
   */
  handleHttpData(data: CommunicationData) {
    const httpData:  ESObject = data.data;
    this.responseData = JSON.stringify(httpData, null, 2);
    this.addLog(`收到HTTP响应: ${httpData.method} ${httpData.url}`);
  }

  /**
   * 添加日志
   */
  addLog(message: string) {
    const timestamp = new Date().toLocaleTimeString();
    this.requestLog.push(`[${timestamp}] ${message}`);
    // 保持日志数量在合理范围内
    if (this.requestLog.length > 50) {
      this.requestLog.shift();
    }
  }

  /**
   * 发送GET请求
   */
  async sendGetRequest() {
    this.isLoading = true;
    this.addLog(`发送GET请求: ${this.requestUrl}`);
    
    try {
      const response: HttpResponse<ESObject>  = await communicationManager.sendHttp('GET', this.requestUrl);
      this.addLog(`GET请求成功: ${response.code} - ${response.message}`);
      promptAction.showToast({ message: 'GET请求成功' });
    } catch (error) {
      this.addLog(`GET请求失败: ${error.message}`);
      promptAction.showToast({ message: 'GET请求失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 发送POST请求
   */
  async sendPostRequest() {
    this.isLoading = true;
    this.addLog(`发送POST请求: ${this.requestUrl}`);
    
    try {
      const data: ESObject = JSON.parse(this.postData);
      const response :HttpResponse<ESObject> = await communicationManager.sendHttp('POST', this.requestUrl, data);
      this.addLog(`POST请求成功: ${response.code} - ${response.message}`);
      promptAction.showToast({ message: 'POST请求成功' });
    } catch (error) {
      this.addLog(`POST请求失败: ${error.message}`);
      promptAction.showToast({ message: 'POST请求失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 发送PUT请求
   */
  async sendPutRequest() {
    this.isLoading = true;
    this.addLog(`发送PUT请求: ${this.requestUrl}`);
    
    try {
      const data: ESObject = JSON.parse(this.postData);
      const response: HttpResponse<ESObject> = await communicationManager.sendHttp('PUT', this.requestUrl, data);
      this.addLog(`PUT请求成功: ${response.code} - ${response.message}`);
      promptAction.showToast({ message: 'PUT请求成功' });
    } catch (error) {
      this.addLog(`PUT请求失败: ${error.message}`);
      promptAction.showToast({ message: 'PUT请求失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 发送DELETE请求
   */
  async sendDeleteRequest() {
    this.isLoading = true;
    this.addLog(`发送DELETE请求: ${this.requestUrl}`);
    
    try {
      const response: HttpResponse<ESObject>  = await communicationManager.sendHttp('DELETE', this.requestUrl);
      this.addLog(`DELETE请求成功: ${response.code} - ${response.message}`);
      promptAction.showToast({ message: 'DELETE请求成功' });
    } catch (error) {
      this.addLog(`DELETE请求失败: ${error.message}`);
      promptAction.showToast({ message: 'DELETE请求失败' });
    } finally {
      this.isLoading = false;
    }
  }

  /**
   * 清空日志
   */
  clearLog() {
    this.requestLog = [];
    this.responseData = '';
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
        
        Text('HTTP通信测试')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center)
        
        Blank()
        
        // 状态指示器
        Row() {
          Circle({ width: 12, height: 12 })
            .fill(this.httpStatus === CommunicationStatus.CONNECTED ? '#00AA00' : '#FF0000')
          Text(this.httpStatus)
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
          // 配置区域
          Column() {
            Text('请求配置')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            // Base URL配置
            Row() {
              Text('Base URL:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '请输入Base URL', text: this.baseUrl })
                .layoutWeight(1)
                .onChange((value: string) => {
                  this.baseUrl = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // 请求URL配置
            Row() {
              Text('请求URL:')
                .fontSize(14)
                .width(80)
              TextInput({ placeholder: '请输入请求URL', text: this.requestUrl })
                .layoutWeight(1)
                .onChange((value: string) => {
                  this.requestUrl = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })

            // POST数据配置
            Column() {
              Text('POST数据 (JSON格式):')
                .fontSize(14)
                .alignSelf(ItemAlign.Start)
                .margin({ bottom: 5 })
              TextArea({ placeholder: '请输入JSON数据', text: this.postData })
                .width('100%')
                .height(80)
                .onChange((value: string) => {
                  this.postData = value;
                })
            }
            .width('100%')
            .margin({ bottom: 10 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(8)
          .margin({ top: 10, bottom: 10 })

          // 操作按钮区域
          Column() {
            Text('HTTP操作')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceEvenly }) {
              Button('GET请求')
                .width(120)
                .height(40)
                .backgroundColor('#007DFF')
                .margin({ bottom: 10 })
                .enabled(!this.isLoading)
                .onClick(() => {
                  this.sendGetRequest();
                })

              Button('POST请求')
                .width(120)
                .height(40)
                .backgroundColor('#36D')
                .margin({ bottom: 10 })
                .enabled(!this.isLoading)
                .onClick(() => {
                  this.sendPostRequest();
                })

              Button('PUT请求')
                .width(120)
                .height(40)
                .backgroundColor('#FF9500')
                .margin({ bottom: 10 })
                .enabled(!this.isLoading)
                .onClick(() => {
                  this.sendPutRequest();
                })

              Button('DELETE请求')
                .width(120)
                .height(40)
                .backgroundColor('#FF3B30')
                .margin({ bottom: 10 })
                .enabled(!this.isLoading)
                .onClick(() => {
                  this.sendDeleteRequest();
                })
            }

            Row() {
              Button('清空日志')
                .width(100)
                .height(35)
                .backgroundColor('#8E8E93')
                .fontSize(14)
                .onClick(() => {
                  this.clearLog();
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

          // 加载状态
          if (this.isLoading) {
            Row() {
              LoadingProgress()
                .color('#007DFF')
                .width(30)
                .height(30)
              Text('请求中...')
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

          // 响应数据显示
          if (this.responseData) {
            Column() {
              Text('响应数据')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .margin({ bottom: 10 })
                .alignSelf(ItemAlign.Start)

              Text(this.responseData)
                .fontSize(12)
                .fontColor('#333333')
                .width('100%')
                .backgroundColor('#F8F8F8')
                .padding(10)
                .borderRadius(4)
                .maxLines(20)
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(8)
            .margin({ bottom: 10 })
          }

          // 日志区域
          Column() {
            Text('请求日志')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })
              .alignSelf(ItemAlign.Start)

            List() {
              ForEach(this.requestLog.slice().reverse(), (log: string, index: number) => {
                ListItem() {
                  Text(log)
                    .fontSize(12)
                    .fontColor('#666666')
                    .width('100%')
                    .padding({ top: 4, bottom: 4 })
                }
              }, (log: string, index: number) => `${index}-${log}`)
            }
            .width('100%')
            .height(200)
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