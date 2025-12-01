import serialPort from "libentry.so";
import prompt from '@ohos.promptAction';
import Logger from '../model/Logger';
import buffer from '@ohos.buffer';
import worker,{MessageEvents} from '@ohos.worker'
import { MQTTClient, MQTTOptionsType, EVENTID } from '../lib/MQTTinstance'
import router from '@ohos.router';

const workerInstance = new worker.ThreadWorker('entry/ets/workers/worker.ts', {name:"first worker in Stage model"});
const TAG = '[IdoUart]'
let uri = 'dataability:///com.ohos.settingsdata.DataAbility'

let uartFd: number = -1;
let oTimer: number = -1

//创建MQTT实例
const MQTTOption: MQTTOptionsType = {
  url: 'mqtt://broker.emqx.io:1883',
  clientId: 'HarmonyOS-MQTT3-Demo',
  topic: 'harmonyos/classic/test',
  qos: 1
}

const MQTTInstance: MQTTClient = MQTTClient.getInstance(MQTTOption)

@Preview
@Entry
@Component
struct Index {
  @State port: string = "/dev/ttyS0"
  @State speed: number = 9600
  // @State sendData: string = "Industio Uart Test"
  @State sendData: string = "00"
  @State realData: number[] = []
  @State readData: string = '' //获取到的16进制数据
  @State message: string = ''
  @State openInfo: string = '打开串口'
  @State result: string = ''
  @State uartRxData: string = ''
  private  scroller: Scroller = new Scroller()

  //MQTT收发
  @State receiveMsg: string = ''
  @State sendMsg: string = '\{"deviceId":"1889232512669929472","properties":{"test2":"' + this.readData + '"}}'

  //定时循环读取
  timerUartRead() {
    Logger.info(TAG, `start timerUartRead`);
    if (uartFd != -1) {
      clearInterval(oTimer)
      oTimer = setInterval(() => {
        if (uartFd != -1) {
          let ret:string = serialPort.read();
          if (ret != null) {
            // Logger.info(TAG, `Lyle uart rx:` + ret);
            workerInstance.postMessage(ret);
          }
        }
        else {
          clearInterval(oTimer);
          Logger.info(TAG, `stop timerUartRead`);
        }
      }, 10)//10ms
    } else {
      Logger.info(TAG, `uart fd is null`)
    }
  }

  workerUartRx() {
    workerInstance.onmessage =  (e:MessageEvents):void => {
      let data:string = e.data
      let i:number,len:number
      let hexStr=""

      if (data != null) {
        Logger.info(TAG, `接收数据:${data}`);
        //this.message += '\n'+`接收数据Ascii:${data} `

        this.uartRxData = data
        len = this.uartRxData.length

        for(i=0;i < len;i++) {
          hexStr += Number.parseInt(data.slice(i,i+1)).toString(16) + " " //转为16进制形式
        }
        this.result += '\n'+`接收数据Hex:${hexStr} `
        this.readData = hexStr
        this.message = this.result
        console.log(this.result)
        Logger.info(TAG, `接收数据Hex:` + hexStr)
      }
    }
  }

  Serialopen() {
    if(this.openInfo == '打开串口'){
      if (uartFd == -1) {
        serialPort.open(this.port, this.speed);
        let ret: number = serialPort.open(this.port, this.speed); //
        // console.log(ret)
        uartFd = ret;
        if (this.result == '') {
          this.result += `串口打开:${ret >= 0 ? "成功" : "失败"}`;
        } else {
          this.result += "\n" + `串口打开:${ret >= 0 ? "成功" : "失败"}`;
        }
        Logger.info(TAG, `serialPort port ${this.port},open result is ${ret}`);

      } else {
        Logger.info(TAG, `serialPort port ${this.port},has been opened!}`);
      }
      if(uartFd >= 0)
      {
        this.timerUartRead();
        this.openInfo = '关闭串口'
      }
    } else {
      let ret: number = serialPort.close();
      this.result += "\n" + `串口关闭:${ret >= 0 ? "成功" : "失败"}`;
      this.message = this.result;
      Logger.info(TAG, `serialPort close result is ${ret}`);
      clearInterval(oTimer);
      this.openInfo = '打开串口';
      uartFd = -1
    }
    this.message = this.result
  }

  Serialwrite(realData:number[]){
    let ret:number
    ret = serialPort.write(realData);
    this.result += "\n"+`发送数据:${realData}`;
    this.message = this.result + '\n';
  }

  onPageShow() {
    this.Serialopen();
    this.workerUartRx();

    let intervalId:number = -1
    if (intervalId == -1) {
      intervalId = setInterval(() => {
        // setTimeout(() => {
        //   this.Serialwrite([0x0A,0x04,0x30,0xA0,0x00,0x0A,0x7E,0x54]);
        // },2000)
        // this.Serialwrite([0xFE,0x03,0x90,0x20,0x00,0x01,0xBC,0xCF]);

        setTimeout(() => {
          this.Serialwrite([0x01, 0x04, 0x00, 0x00, 0x00, 0x02, 0x71, 0xCB]);
        },2000)
        this.Serialwrite([0x01, 0x04, 0x00, 0x00, 0x00, 0x02, 0x71, 0xCB]);
        this.message = this.result + '\n';
        this.sendMsg = '\{"deviceId":"1889232512669929472","properties":{"test2":"' + "test" + '"}}'
        console.log("看看",this.sendMsg)
        if (this.sendMsg) {
          MQTTInstance.pushMessage(this.sendMsg)
          this.sendMsg = ''
        }
      },4000)
    }

  }

  onPageHide() {
    if (uartFd != -1) {
      clearInterval(oTimer);
      serialPort.close();
    }
  }

  build() {
    Scroll() {
      Column() {
        // 导航按钮
        Column() {
          Button('集成通信测试')
            .fontSize(16)
            .width('100%')
            .height(45)
            .backgroundColor('#007DFF')
            .margin({ bottom: 12 })
            .onClick(() => {
              router.pushUrl({
                url: 'pages/CommunicationTestMain'
              }).catch((error: Error) => {
                console.error('Navigation failed:', error);
              });
            })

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
        .padding({ left: 16, right: 16, top: 16 })

        Row() {
          Text('串口节点')
            .fontSize(12)
            .margin(5)
            .textAlign(TextAlign.Center)
            .width('15%')

          TextInput({ placeholder: "请输入串口节点", text: `${this.port}` })
            .fontSize(12)
            .margin(5)
            .padding({ left: 10, right: 10 })
            .width('35%')
            .borderRadius(12)
            .onChange((value: string) => {
              this.port = value;
              Logger.info(TAG, `This port is ${this.port}`);
            })
          Text('串口速率')
            .fontSize(12)
            .margin(5)
            .textAlign(TextAlign.Center)
            .width('15%')
          TextInput({ placeholder: "默认:" + this.speed  })
            .fontSize(12)
            .margin(5)
            .padding({ left: 10, right: 10 })
            .width('35%')
            .borderRadius(12)
            .onChange((value: string) => {
              this.speed =Number.parseInt(value);
              Logger.info(TAG, `This speed is ${this.speed}`);
            })
        }
        .margin({ top: 10,right: 10})
        .height('6%')

        Row() {
          Button({ type: ButtonType.Normal }) {
            Text(this.openInfo)
              .fontSize(12)
              .fontColor(Color.White)
          }
          .fontWeight(FontWeight.Bold)
          .height('100%')
          .margin(5)
          .width('40%')
          .borderRadius(14)
          .onClick(() => {

            if (this.port == null && this.port == "") {
              prompt.showToast({ message: '串口路径不能为空' })
              return
            }

            if (this.port.indexOf("/dev/tty") == -1) {
              prompt.showToast({ message: '请输入正确的串口节点' })
              return
            }
            if(this.openInfo == '打开串口'){
              if (uartFd == -1) {
                serialPort.open(this.port, this.speed);
                let ret: number = serialPort.open(this.port, this.speed); //
                // console.log(ret)
                uartFd = ret;
                if (this.result == '') {
                  this.result += `串口打开:${ret >= 0 ? "成功" : "失败"}`;
                } else {
                  this.result += "\n" + `串口打开:${ret >= 0 ? "成功" : "失败"}`;
                }
                Logger.info(TAG, `serialPort port ${this.port},open result is ${ret}`);

              } else {
                Logger.info(TAG, `serialPort port ${this.port},has been opened!}`);
              }
              if(uartFd >= 0)
              {
                this.timerUartRead();
                this.openInfo = '关闭串口'
              }
            } else {
              let ret: number = serialPort.close();
              this.result += "\n" + `串口关闭:${ret >= 0 ? "成功" : "失败"}`;
              this.message = this.result;
              Logger.info(TAG, `serialPort close result is ${ret}`);
              clearInterval(oTimer);
              this.openInfo = '打开串口';
              uartFd = -1
            }

            this.message = this.result
          })

          Text('发送数据:')
            .fontSize(12)
            .margin(5)
            .textAlign(TextAlign.Center)
            .width('15%')
        }
        .margin({ top: 10 })
        .height('6%')


        Row() {
          TextInput({ placeholder: '请输入发送数据(默认:' + this.sendData + ')'})
            .fontSize(18)
            .margin(5)
            .padding({ left: 10, right: 10})
            .width('95%')
            .height('100%')
            .borderRadius(12)
            .onChange((value: string) => {
              this.sendData = value
              Logger.info(TAG, `This send data is ${this.sendData}`);
              Logger.info(TAG, `This send data is ${this.realData}`);
            })
        }
        .margin({ top: 10,bottom:10})
        .height('20%')

        Row() {
          Button({ type: ButtonType.Normal }) {
            Text("发送数据")
              .fontSize(12)
              .fontColor(Color.White)
          }
          .fontWeight(FontWeight.Bold)
          .height('100%')
          .margin(5)
          .width('30%')
          .borderRadius(14)
          .onClick(() => {
            if (uartFd == -1) {
              prompt.showToast({ message: '请先打开串口' })
              return
            }
            if (this.sendData == null && this.sendData == "") {
              prompt.showToast({ message: '发送数据不能为空' })
              return
            }

            console.log("realData:",this.realData)
            //字符串发送
            let ret: number
            let intervalId:number = -1

            if (intervalId == -1) {
              intervalId = setInterval(() => {
                setTimeout(() => {
                  let realData1:number[] = [0x0A,0x04,0x30,0xA0,0x00,0x0A,0x7E,0x54]
                  ret = serialPort.write(realData1);
                  this.result += "\n"+`发送数据:${realData1}`;
                  console.log(this.result)
                  this.message = this.result + '\n';
                },2000)
                let realData2:number[] = [0xFE,0x03,0x90,0x20,0x00,0x01,0xBC,0xCF]
                ret = serialPort.write(realData2);
                this.result += "\n"+`发送数据:${realData2}`;
                console.log(this.result)
                this.message = this.result + '\n';
              },4000)
            }
          })

          Button({ type: ButtonType.Normal }) {
            Text("清空数据")
              .fontSize(12)
              .fontColor(Color.White)
          }
          .fontWeight(FontWeight.Bold)
          .height('100%')
          .margin(5)
          .width('30%')
          .borderRadius(14)
          .onClick(() => {
            this.message = '';
            this.result = '';
            Logger.info(TAG, `clean text data`);
          })
        }
        .height('5%')
        .margin({ bottom: 10})
        Scroll(this.scroller) {
          Column() {
            Text(this.message)
              .fontSize(12)
              .size({ width: '100%' })
              .constraintSize({ minHeight: 30 })
              .margin({ top: 10, bottom: 10 })
              .padding(10)
              .textAlign(TextAlign.Start)
          }.size({ width: '100%' })
          .constraintSize({ minHeight: 300 })
          .justifyContent(FlexAlign.Start)

        }
        .width('95%')
        .height('55%')
        .border({ width: 1, style: BorderStyle.Solid, radius: 10 })

      }
    }
    .layoutWeight(1)
  }
}
