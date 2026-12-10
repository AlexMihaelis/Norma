import { Component, inject } from '@angular/core';
import { ProfileReminderService } from '../../core/profile-reminder.service';

/**
 * Карточка-напоминание о недозаполненном профиле в правом верхнем углу.
 * Показывается сама (два раза в день), клик ведет в профиль с открытой формой.
 */
@Component({
  selector: 'app-reminder-toast',
  templateUrl: './reminder-toast.component.html',
  styleUrl: './reminder-toast.component.scss',
})
export class ReminderToastComponent {
  protected readonly reminder = inject(ProfileReminderService);
}
