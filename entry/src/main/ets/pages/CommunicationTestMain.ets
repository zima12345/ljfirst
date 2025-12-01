/*
 * 通信测试主导航页面
 * 提供到各个通信测试页面的导航入口
 */
import router from '@ohos.router';
import { communicationManager } from '../lib/CommunicationManager';

@Entry
@Component
struct CommunicationTestMain {
  @State currentTime: string = '';
  @State appVersion: string = '1.0.0';
  
  private timeInterval: number = -1;

  aboutToAppear() {
    this.updateTime();
    this.startTimeUpdate();
  }

  aboutToDisappear() {
    if (this.timeInterval !== -1) {
      clearInterval(this.timeInterval);
    }
  }

  /**
   * 更新时间显示
   */
  updateTime() {
    const now = new Date();
    this.currentTime = now.toLocaleString();
  }

  /**
   * 开始时间更新
   */
  startTimeUpdate() {
    this.timeInterval = setInterval(() => {
      this.updateTime();
    }, 1000);
  }

  /**
   * 导航到指定页面
   */
  navigateToPage(url: string) {
    router.pushUrl({
      url: url
    }).catch((error: Error) => {
      console.error('Navigation failed:', error);
    });
  }

  build() {
    Column() {
      // 顶部状态栏
      Column() {
        Row() {
          Text('HarmonyOS 网关通信测试')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
        }
        .width('100%')
        .height(60)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#007DFF')

        // 时间显示
        Row() {
          Text(this.currentTime)
            .fontSize(14)
            .fontColor('#666666')
          Blank()
          Text(`版本: ${this.appVersion}`)
            .fontSize(14)
            .fontColor('#666666')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .backgroundColor('#F8F8F8')
      }

      // 主要内容区域
      Scroll() {
        Column() {
          // 欢迎信息
          Column() {
            Text('🌐 网关通信测试平台')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#333333')
              .margin({ bottom: 8 })

            Text('集成HTTP、MQTT、串口三种通信方式，提供统一的测试接口')
              .fontSize(14)
              .fontColor('#666666')
              .textAlign(TextAlign.Center)
              .margin({ bottom: 16 })
          }
          .width('100%')
          .padding(20)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ top: 16, bottom: 16 })

          // 通信测试模块
          Column() {
            Text('通信测试模块')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor('#333333')
              .margin({ bottom: 16 })
              .alignSelf(ItemAlign.Start)

            // HTTP测试卡片
            Column() {
              Row() {
                Column() {
                  Text('🌐 HTTP通信测试')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#007DFF')
                    .alignSelf(ItemAlign.Start)
                  Text('测试HTTP请求功能')
                    .fontSize(12)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                    .alignSelf(ItemAlign.Start)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('进入测试')
                  .width(80)
                  .height(35)
                  .backgroundColor('#007DFF')
                  .fontSize(12)
                  .onClick(() => {
                    this.navigateToPage('pages/HttpTestPage');
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#F8F9FF')
              .borderRadius(8)
              .margin({ bottom: 12 })
            }
            .width('100%')

            // MQTT测试卡片
            Column() {
              Row() {
                Column() {
                  Text('📡 MQTT通信测试')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#36D')
                    .alignSelf(ItemAlign.Start)
                  Text('测试MQTT消息传输功能')
                    .fontSize(12)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                    .alignSelf(ItemAlign.Start)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('进入测试')
                  .width(80)
                  .height(35)
                  .backgroundColor('#36D')
                  .fontSize(12)
                  .onClick(() => {
                    this.navigateToPage('pages/MqttTestPage');
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#F0F9FF')
              .borderRadius(8)
              .margin({ bottom: 12 })
            }
            .width('100%')

            // 串口测试卡片
            Column() {
              Row() {
                Column() {
                  Text('🔌 串口通信测试')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#FF9500')
                    .alignSelf(ItemAlign.Start)
                  Text('测试串口数据传输功能')
                    .fontSize(12)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                    .alignSelf(ItemAlign.Start)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('进入测试')
                  .width(80)
                  .height(35)
                  .backgroundColor('#FF9500')
                  .fontSize(12)
                  .onClick(() => {
                    this.navigateToPage('pages/SerialTestPage');
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#FFF8F0')
              .borderRadius(8)
              .margin({ bottom: 12 })
            }
            .width('100%')

            // 缓存测试卡片
            Column() {
              Row() {
                Column() {
                  Text('💾 缓存系统测试')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#673AB7')
                    .alignSelf(ItemAlign.Start)
                  Text('测试加密缓存管理功能')
                    .fontSize(12)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                    .alignSelf(ItemAlign.Start)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('进入测试')
                  .width(80)
                  .height(35)
                  .backgroundColor('#673AB7')
                  .fontSize(12)
                  .onClick(() => {
                    this.navigateToPage('pages/CacheTestPage');
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#F3E5F5')
              .borderRadius(8)
              .margin({ bottom: 12 })
            }
            .width('100%')


            Button('线程管理测试')
              .fontSize(16)
              .width('100%')
              .height(45)
              .backgroundColor('#00C853')
              .margin({ bottom: 16 })
              .onClick(() => {
                router.pushUrl({
                  url: 'pages/ThreadTestPage'
                }).catch((error: Error) => {
                  console.error('Navigation failed:', error);
                });
              })
          }
          .width('100%')
          .padding(20)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 其他功能模块
          Column() {
            Text('其他功能')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor('#333333')
              .margin({ bottom: 16 })
              .alignSelf(ItemAlign.Start)

            // 原始功能页面
            Column() {
              Row() {
                Column() {
                  Text('🏠 原始功能页面')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#8E8E93')
                    .alignSelf(ItemAlign.Start)
                  Text('查看原始的综合测试页面')
                    .fontSize(12)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                    .alignSelf(ItemAlign.Start)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('进入')
                  .width(80)
                  .height(35)
                  .backgroundColor('#8E8E93')
                  .fontSize(12)
                  .onClick(() => {
                    this.navigateToPage('pages/Index');
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#F8F8F8')
              .borderRadius(8)
              .margin({ bottom: 12 })
            }
            .width('100%')

            // HTTP工具演示页面
            Column() {
              Row() {
                Column() {
                  Text('🛠️ HTTP工具演示')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#8E8E93')
                    .alignSelf(ItemAlign.Start)
                  Text('查看HTTP工具的详细演示')
                    .fontSize(12)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                    .alignSelf(ItemAlign.Start)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('进入')
                  .width(80)
                  .height(35)
                  .backgroundColor('#8E8E93')
                  .fontSize(12)
                  .onClick(() => {
                    this.navigateToPage('pages/HttpUtilDemo');
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#F8F8F8')
              .borderRadius(8)
              .margin({ bottom: 12 })
            }
            .width('100%')
          }
          .width('100%')
          .padding(20)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 系统信息
          Column() {
            Text('系统信息')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor('#333333')
              .margin({ bottom: 16 })
              .alignSelf(ItemAlign.Start)

            Column() {
              Row() {
                Text('• 支持HTTP GET/POST/PUT/DELETE请求')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width('100%')
                  .margin({ bottom: 8 })
              }
              Row() {
                Text('• 支持MQTT消息发布和订阅')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width('100%')
                  .margin({ bottom: 8 })
              }
              Row() {
                Text('• 支持串口数据读写操作')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width('100%')
                  .margin({ bottom: 8 })
              }
              Row() {
                Text('• 统一的通信管理器接口')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width('100%')
                  .margin({ bottom: 8 })
              }
              Row() {
                Text('• 实时状态监控和日志记录')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width('100%')
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(20)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 底部版权信息
          Column() {
            Text('© 2024 HarmonyOS Gateway Project')
              .fontSize(12)
              .fontColor('#999999')
              .margin({ bottom: 4 })
            Text('集成通信测试平台')
              .fontSize(12)
              .fontColor('#999999')
          }
          .width('100%')
          .padding(16)
          .margin({ bottom: 20 })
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